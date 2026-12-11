package com.example.cat_cam

import android.Manifest
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.edit
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.lifecycle.lifecycleScope
import com.example.cat_cam.data.CatStatusStore
import com.example.cat_cam.detect.PetDetector
import com.example.cat_cam.live.CatLiveUpdateNotifier
import com.example.cat_cam.live.FloatingCatService
import com.example.cat_cam.ui.CatSceneRenderer
import com.example.cat_cam.widget.CatCamWidgetReceiver
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.launch

/**
 * Flutter 화면 + Flutter로 못 만드는 안드로이드 기능(위젯, Live Update 알림, 떠다니는 고양이)을 잇는 통로.
 * Dart 쪽은 lib/native/native_bridge.dart.
 */
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        migrateNativePrefs(this)
        super.onCreate(savedInstanceState)
        CatStatusStore.load(this)
        CatSceneRenderer.ensurePartsLoaded(this)
        CatLiveUpdateNotifier.ensureChannel(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "catcam/pet_detection")
            .setStreamHandler(PetDetector)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "catcam/native").setMethodCallHandler { call, result ->
            val context = applicationContext
            when (call.method) {
                "startPetDetection" -> {
                    val args = call.arguments as? Map<*, *>
                    val trackId = args?.get("trackId") as? String
                    val camName = args?.get("cameraName") as? String
                    val geminiApiKey = args?.get("geminiApiKey") as? String
                    val aiProxyUrl = args?.get("aiProxyUrl") as? String
                    val gridPreset = args?.get("gridPreset") as? String
                    val enforceDailyQuota = args?.get("enforceDailyQuota") as? Boolean ?: false
                    if (trackId.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "trackId is required", null)
                    } else {
                        PetDetector.start(
                            context,
                            trackId,
                            camName,
                            geminiApiKey = geminiApiKey,
                            aiProxyUrl = aiProxyUrl,
                            gridPreset = gridPreset,
                            enforceDailyQuota = enforceDailyQuota,
                        )
                        result.success(null)
                    }
                }
                "setPetVlmGridPreset" -> {
                    val preset = call.arguments as? String
                    if (!preset.isNullOrBlank()) {
                        PetDetector.setVlmGridPreset(preset)
                    }
                    result.success(null)
                }
                "getAppFilesDir" -> result.success(context.filesDir.absolutePath)
                "stopPetDetection" -> {
                    PetDetector.stop()
                    result.success(null)
                }
                "isPetModelCached" -> result.success(PetDetector.isModelCached(context))
                "status" -> result.success(statusMap(context))
                "reportDetection" -> lifecycleScope.launch {
                    val detected = call.arguments as? Boolean ?: false
                    CatSceneRenderer.ensurePartsLoaded(context)
                    val cur = CatStatusStore.load(context)
                    val snap = if (detected) {
                        CatSceneRenderer.renderCatFrame(
                            0L,
                            96,
                            cur.cameraName,
                            CatSceneRenderer.modeOf(CatStatusStore.resolvedAnimMode(cur)),
                            skin = cur.catSkin,
                            breed = cur.catBreed,
                        )
                    } else null
                    CatStatusStore.reportDetection(
                        context, detected = detected, snapshot = snap,
                    )
                    result.success(null)
                }
                "setPetStatus" -> lifecycleScope.launch {
                    val m = call.arguments as? Map<*, *>
                    CatStatusStore.setPetStatus(
                        context,
                        text = m?.get("text") as? String ?: "",
                        sinceMillis = (m?.get("since") as? Number)?.toLong() ?: 0L,
                        by = m?.get("by") as? String ?: "",
                        kind = m?.get("kind") as? String ?: "",
                    )
                    result.success(null)
                }
                "setAnimMode" -> lifecycleScope.launch {
                    CatStatusStore.setAnimMode(context, call.arguments as? String ?: "play")
                    result.success(null)
                }
                "setViewerMode" -> lifecycleScope.launch {
                    val on = call.arguments as? Boolean ?: false
                    CatStatusStore.setViewerMode(context, on)
                    result.success(null)
                }
                "setAiDeveloperMode" -> lifecycleScope.launch {
                    val on = call.arguments as? Boolean ?: false
                    CatStatusStore.setAiDeveloperMode(context, on)
                    result.success(null)
                }
                "updateAiDetection" -> lifecycleScope.launch {
                    val m = call.arguments as? Map<*, *>
                    val detected = m?.get("detected") as? Boolean ?: false
                    val mode = m?.get("mode") as? String ?: "walk"
                    CatStatusStore.updateAiDetection(context, detected, mode)
                    result.success(null)
                }
                "setCatSkin" -> lifecycleScope.launch {
                    CatStatusStore.setCatSkin(context, call.arguments as? String ?: "nanobanana")
                    result.success(null)
                }
                "setCatBreed" -> lifecycleScope.launch {
                    CatStatusStore.setCatBreed(context, call.arguments as? String ?: "cheese_tabby")
                    result.success(null)
                }
                "setLiveUpdateEnabled" -> lifecycleScope.launch {
                    CatStatusStore.setLiveUpdateEnabled(context, call.arguments as? Boolean ?: true)
                    result.success(null)
                }
                "canPostPromoted" -> result.success(
                    Build.VERSION.SDK_INT < 36 || CatLiveUpdateNotifier.canPostPromoted(context),
                )
                "openNotificationSettings" -> {
                    startActivity(
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                    )
                    result.success(null)
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33) {
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7)
                    }
                    result.success(null)
                }
                "pinWidget" -> lifecycleScope.launch {
                    runCatching {
                        GlanceAppWidgetManager(context).requestPinGlanceAppWidget(CatCamWidgetReceiver::class.java)
                    }
                    result.success(null)
                }
                "floatingCatRunning" -> result.success(FloatingCatService.running.value)
                "startFloatingCat" -> {
                    val cur = CatStatusStore.load(context)
                    if (!cur.isViewerMode) {
                        FloatingCatService.stop(context)
                        result.success(false)
                    } else if (FloatingCatService.canDraw(context)) {
                        FloatingCatService.start(context)
                        result.success(true)
                    } else {
                        // "다른 앱 위에 표시" 설정으로 보낸다. 허용하고 돌아와서 다시 누르면 뜬다.
                        startActivity(FloatingCatService.permissionIntent(context))
                        result.success(false)
                    }
                }
                "stopFloatingCat" -> {
                    FloatingCatService.stop(context)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7) {
            // 알림 권한을 받으면 Live Update 알림을 다시 띄운다.
            lifecycleScope.launch {
                CatStatusStore.setLiveUpdateEnabled(this@MainActivity, CatStatusStore.state.value.liveUpdateEnabled)
            }
        }
    }

    private fun statusMap(context: Context): Map<String, Any?> {
        val s = CatStatusStore.load(context)
        val file = CatStatusStore.snapshotFile(context)
        return mapOf(
            "detected" to s.detected,
            "lastSeenMillis" to s.lastSeenMillis,
            "cameraName" to s.cameraName,
            "confidence" to s.confidence,
            "liveUpdateEnabled" to s.liveUpdateEnabled,
            "snapshotPath" to if (file.exists()) file.absolutePath else null,
            "snapshotVersion" to s.snapshotVersion,
            "animMode" to CatStatusStore.resolvedAnimMode(s),
            "catSkin" to s.catSkin,
            "catBreed" to s.catBreed,
            "isViewerMode" to s.isViewerMode,
            "aiDeveloperMode" to s.aiDeveloperMode,
        )
    }

    companion object {
        private const val FLUTTER_PREFS = "FlutterSharedPreferences"
        private const val MIGRATED = "flutter.native_migrated_v1"

        /**
         * 예전 네이티브 앱(Compose)에서 업데이트한 경우: 역할·카메라 ID·비밀키·연동 목록을
         * Flutter shared_preferences 저장소로 한 번 옮긴다 → 다시 QR을 찍지 않아도 된다.
         * 키 이름은 lib/pairing/pairing_store.dart와 같다 (Flutter는 앞에 "flutter."를 붙여 저장한다).
         */
        fun migrateNativePrefs(context: Context) {
            val flutter = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
            if (flutter.getBoolean(MIGRATED, false)) return
            val pairing = context.getSharedPreferences("pairing", Context.MODE_PRIVATE)
            val role = context.getSharedPreferences("device_role", Context.MODE_PRIVATE)
            flutter.edit {
                for (key in listOf(
                    "camera_id", "camera_secret", "camera_name", "camera_members", "camera_blocked",
                    "cameras", "selected_camera", "viewer_id", "viewer_name",
                )) {
                    pairing.getString(key, null)?.let { putString("flutter.$key", it) }
                }
                // 예전 단일 카메라 저장값(paired_uri)은 예전 앱이 이미 cameras로 옮겼다.
                role.getString("role", null)?.let { putString("flutter.role", it.lowercase()) }
                putBoolean(MIGRATED, true)
            }
        }
    }
}
