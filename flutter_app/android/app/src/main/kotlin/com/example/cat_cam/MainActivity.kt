package com.example.cat_cam

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.util.Base64
import java.io.ByteArrayOutputStream
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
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
                "saveVideoToGallery" -> lifecycleScope.launch {
                    val path = call.arguments as? String
                    val err = withContext(Dispatchers.IO) { saveVideoToGallery(context, path) }
                    result.success(err)
                }
                "forceSpeakerphone" -> {
                    val on = call.arguments as? Boolean ?: true
                    forceSpeakerphone(context, on)
                    result.success(null)
                }
                "extractVideoThumbnail" -> lifecycleScope.launch {
                    val path = call.arguments as? String
                    val b64 = withContext(Dispatchers.IO) { extractVideoThumbnail(path) }
                    result.success(b64)
                }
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

    private fun extractVideoThumbnail(path: String?): String? {
        if (path.isNullOrBlank()) return null
        val file = File(path)
        if (!file.exists()) return null
        val retriever = MediaMetadataRetriever()
        return runCatching {
            retriever.setDataSource(path)
            val raw = retriever.getFrameAtTime(1_000_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: retriever.getFrameAtTime(0L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return@runCatching null
            val targetW = 180
            val scale = if (raw.width > targetW) targetW.toFloat() / raw.width.toFloat() else 1f
            val targetH = (raw.height * scale).toInt().coerceAtLeast(1)
            val scaled = if (scale < 1f) Bitmap.createScaledBitmap(raw, targetW, targetH, true) else raw
            val out = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.JPEG, 65, out)
            if (scaled !== raw) scaled.recycle()
            raw.recycle()
            Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
        }.getOrNull().also {
            runCatching { retriever.release() }
        }
    }

    private fun forceSpeakerphone(context: Context, on: Boolean) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (on) {
                    val speaker = am.availableCommunicationDevices.firstOrNull {
                        it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                    }
                    if (speaker != null) {
                        am.setCommunicationDevice(speaker)
                    }
                } else {
                    am.clearCommunicationDevice()
                }
            }
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = on
        }
    }

    private fun saveVideoToGallery(context: Context, path: String?): String? {
        if (path.isNullOrBlank()) return "저장할 영상 파일 경로가 없어요"
        val src = File(path)
        if (!src.exists()) return "영상 파일을 찾을 수 없어요"
        val fileName = src.name.ifBlank { "catcam_${System.currentTimeMillis()}.mp4" }
        return runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Video.Media.DISPLAY_NAME, fileName)
                    put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                    put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/CatCam")
                    put(MediaStore.Video.Media.IS_PENDING, 1)
                }
                val resolver = context.contentResolver
                val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
                    ?: return "갤러리에 파일을 만들지 못했어요"
                try {
                    resolver.openOutputStream(uri)?.use { out ->
                        src.inputStream().use { input -> input.copyTo(out) }
                    } ?: return "갤러리 파일 쓰기에 실패했어요"
                    values.clear()
                    values.put(MediaStore.Video.Media.IS_PENDING, 0)
                    resolver.update(uri, values, null, null)
                } catch (e: Exception) {
                    resolver.delete(uri, null, null)
                    throw e
                }
            } else {
                @Suppress("DEPRECATION")
                val moviesDir = File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES),
                    "CatCam",
                )
                moviesDir.mkdirs()
                val dst = File(moviesDir, fileName)
                src.copyTo(dst, overwrite = true)
                MediaScannerConnection.scanFile(context, arrayOf(dst.absolutePath), arrayOf("video/mp4"), null)
            }
            null
        }.getOrElse { it.message ?: "갤러리 저장에 실패했어요" }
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
