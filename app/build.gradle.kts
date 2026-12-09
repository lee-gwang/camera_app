plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

/**
 * Firebase 설정을 저장소 밖의 local.env(저장소 루트, git 제외)에서 읽어서
 * Firebase가 자동 초기화에 쓰는 문자열 리소스로 넣는다.
 * 파일이 없으면 Firebase 없이 빌드되고, 앱은 같은 와이파이(LAN) 연결만 쓴다.
 */
val firebaseValues: Map<String, String> = run {
    val file = rootProject.file("local.env")
    if (!file.exists()) return@run emptyMap()
    val env = file.readLines()
        .map { it.trim() }
        .filter { it.isNotEmpty() && !it.startsWith("#") && "=" in it }
        .associate { it.substringBefore("=").trim() to it.substringAfter("=").trim() }
    val need = listOf("FIREBASE_ANDROID_APP_ID", "FIREBASE_ANDROID_API_KEY", "FIREBASE_PROJECT_ID", "FIREBASE_SENDER_ID")
    if (need.any { env[it].isNullOrEmpty() }) return@run emptyMap()
    mapOf(
        "google_app_id" to env.getValue("FIREBASE_ANDROID_APP_ID"),
        "google_api_key" to env.getValue("FIREBASE_ANDROID_API_KEY"),
        "project_id" to env.getValue("FIREBASE_PROJECT_ID"),
        "gcm_defaultSenderId" to env.getValue("FIREBASE_SENDER_ID"),
    )
}

android {
    namespace = "com.example.cat_cam"
    compileSdk {
        version = release(37)
    }

    defaultConfig {
        applicationId = "com.example.cat_cam"
        minSdk = 24
        targetSdk = 37
        versionCode = 1
        versionName = "1.0"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        firebaseValues.forEach { (name, value) -> resValue("string", name, value) }
    }

    buildTypes {
        release {
            optimization {
                enable = true
                packageScope = setOf("androidx.**", "kotlin.**", "kotlinx.**")
            }
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
    buildFeatures {
        compose = true
        resValues = true
    }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.graphics)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.glance.appwidget)
    implementation(libs.androidx.glance.material3)
    implementation(libs.stream.webrtc)
    implementation(libs.zxing.core)
    implementation(libs.play.services.code.scanner)
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.firestore)
    implementation(libs.firebase.auth)
    testImplementation(libs.junit)
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.espresso.core)
    androidTestImplementation(libs.androidx.junit)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
    debugImplementation(libs.androidx.compose.ui.tooling)
}