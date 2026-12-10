plugins {
    id("com.android.application")
    // 홈·잠금화면 위젯(Jetpack Glance)이 Compose 런타임을 쓴다.
    id("org.jetbrains.kotlin.plugin.compose")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.cat_cam"
    // permission_handler_android가 37 이상을 요구 (Flutter 기본값은 36)
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // 예전 네이티브 앱과 같은 ID → 그 위에 업데이트로 설치된다 (Firebase 안드로이드 앱도 이 이름으로 등록됨).
        applicationId = "com.example.cat_cam"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // pubspec.yaml의 version (1.1.0+2 → versionName 1.1.0, versionCode 2)
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // 릴리스 빌드 중 lint가 CI(JDK 17)에서 자체 버그로 죽음 (NoSuchMethodError in JavaDocParser) → 릴리스 lint 생략
    lint {
        checkReleaseBuilds = false
    }

    buildFeatures {
        compose = true
    }

    buildTypes {
        release {
            // 아직 배포용 키가 없어서 디버그 키로 서명 (예전 앱도 디버그 키 → 업데이트 설치 가능).
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.glance:glance-appwidget:1.2.0")
    implementation("androidx.glance:glance-material3:1.2.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.9.4")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    // [보관] MediaPipe EfficientDet-Lite0 의존성 (현재는 YOLOv10s ONNX 사용)
    // implementation("com.google.mediapipe:tasks-vision:0.10.21")
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.20.0")
    // flutter_webrtc가 런타임에 포함하는 WebRTC 타입(VideoTrack, VideoSink)을 컴파일 시점에 참조
    compileOnly("io.github.webrtc-sdk:android:150.7871.09")
}
