package com.example.cat_cam.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.core.content.edit
import androidx.glance.appwidget.updateAll
import com.example.cat_cam.live.CatLiveTickerService
import com.example.cat_cam.live.CatLiveUpdateNotifier
import com.example.cat_cam.ui.CatSceneRenderer
import com.example.cat_cam.widget.CatCamWidget
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.File

/** 위젯·알림·앱 화면이 함께 보는 고양이 감지 상태. */
data class CatStatus(
    val detected: Boolean = false,
    val lastSeenMillis: Long = 0L,
    val cameraName: String = "거실",
    val confidence: Int = 0,
    val liveUpdateEnabled: Boolean = true,
    val snapshotVersion: Long = 0L,
    /** 지금 하고 있는 행동 (예: "장난감이랑 놀고 있어요"). */
    val activity: String = "",
    /** 이번에 감지되기 시작한 시각. */
    val detectedSinceMillis: Long = 0L,
    /** 반려동물 지금 상태 (기록 탭에서 가족이 고른 것, 예: "산책 중"). 비어 있으면 없음. */
    val petText: String = "",
    /** 그 상태가 시작된 시각. */
    val petSinceMillis: Long = 0L,
    /** 그 상태를 시작한 사람 별명. */
    val petBy: String = "",
    /** 치즈 애니메이션 동작 모드 (play / sleep / walk / hospital). */
    val animMode: String = "play",
    /** 고양이 스킨 (classic / nanobanana). */
    val catSkin: String = "nanobanana",
    /** 코드 벡터 고양이 품종 ID (cheese_tabby .. sphynx). */
    val catBreed: String = "cheese_tabby",
    /** 현재 기기가 '보는 폰(viewer)' 역할인지 여부. 카메라/미지정 모드에서는 플로팅/위젯/라이브 알림을 끈다. */
    val isViewerMode: Boolean = false,
    /** 개발자 AI 모드: 켜져 있으면 실시간 AI 감지만 반영하고, 미감지 시 'walk'(산책) 기본값. */
    val aiDeveloperMode: Boolean = false,
    /** 실시간 카메라 AI 감지 여부. */
    val aiDetected: Boolean = false,
    /** 실시간 카메라 AI 감지 동작 모드. */
    val aiAnimMode: String = "walk",
)

/**
 * 감지 결과를 SharedPreferences + 내부 저장소 스냅샷 파일에 저장하고,
 * 저장할 때마다 홈/잠금화면 위젯과 지속 알림을 갱신한다.
 *
 * 나중에 실제 CCTV/카메라 감지 파이프라인이 붙으면 [reportDetection]만 호출하면 된다.
 */
object CatStatusStore {
    private const val PREFS = "cat_status"
    private const val KEY_DETECTED = "detected"
    private const val KEY_LAST_SEEN = "last_seen"
    private const val KEY_CAMERA = "camera"
    private const val KEY_CONFIDENCE = "confidence"
    private const val KEY_LIVE = "live_update"
    private const val KEY_SNAPSHOT_VER = "snapshot_ver"
    private const val KEY_ACTIVITY = "activity"
    private const val KEY_SINCE = "since"
    private const val KEY_PET_TEXT = "pet_text"
    private const val KEY_PET_SINCE = "pet_since"
    private const val KEY_PET_BY = "pet_by"
    private const val KEY_ANIM_MODE = "anim_mode"
    private const val KEY_CAT_SKIN = "cat_skin"
    private const val KEY_CAT_BREED = "cat_breed"
    private const val KEY_VIEWER_MODE = "is_viewer_mode"
    private const val KEY_AI_DEV_MODE = "ai_developer_mode"
    private const val KEY_AI_DETECTED = "ai_detected"
    private const val KEY_AI_ANIM_MODE = "ai_anim_mode"
    private const val SNAPSHOT_FILE = "latest_snapshot.jpg"

    fun normalizeSkin(raw: String?): String = if (raw == "classic") "classic" else "nanobanana"
    fun normalizeBreed(raw: String?): String = if (raw.isNullOrBlank()) "cheese_tabby" else raw

    private val _state = MutableStateFlow(CatStatus())
    val state: StateFlow<CatStatus> = _state.asStateFlow()

    fun load(context: Context): CatStatus {
        val p = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val status = CatStatus(
            detected = p.getBoolean(KEY_DETECTED, false),
            lastSeenMillis = p.getLong(KEY_LAST_SEEN, 0L),
            cameraName = p.getString(KEY_CAMERA, "거실") ?: "거실",
            confidence = p.getInt(KEY_CONFIDENCE, 0),
            liveUpdateEnabled = p.getBoolean(KEY_LIVE, true),
            snapshotVersion = p.getLong(KEY_SNAPSHOT_VER, 0L),
            activity = p.getString(KEY_ACTIVITY, "") ?: "",
            detectedSinceMillis = p.getLong(KEY_SINCE, 0L),
            petText = p.getString(KEY_PET_TEXT, "") ?: "",
            petSinceMillis = p.getLong(KEY_PET_SINCE, 0L),
            petBy = p.getString(KEY_PET_BY, "") ?: "",
            animMode = p.getString(KEY_ANIM_MODE, "play") ?: "play",
            catSkin = normalizeSkin(p.getString(KEY_CAT_SKIN, "nanobanana")),
            catBreed = normalizeBreed(p.getString(KEY_CAT_BREED, "cheese_tabby")),
            isViewerMode = p.getBoolean(KEY_VIEWER_MODE, false),
            aiDeveloperMode = p.getBoolean(KEY_AI_DEV_MODE, false),
            aiDetected = p.getBoolean(KEY_AI_DETECTED, false),
            aiAnimMode = p.getString(KEY_AI_ANIM_MODE, "walk") ?: "walk",
        )
        _state.value = status
        return status
    }

    fun snapshotFile(context: Context): File = File(context.applicationContext.filesDir, SNAPSHOT_FILE)

    /** 위젯용으로 작게 줄인 최근 스냅샷 (위젯 RemoteViews 비트맵 용량 제한 대비). */
    fun loadSnapshot(context: Context, maxSide: Int = 480): Bitmap? {
        val file = snapshotFile(context)
        if (!file.exists()) return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= maxSide && bounds.outHeight / (sample * 2) >= maxSide) {
            sample *= 2
        }
        return BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    /** 카메라 감지 결과 보고. snapshot이 있으면 최근 스냅샷으로 저장한다. */
    suspend fun reportDetection(
        context: Context,
        detected: Boolean,
        snapshot: Bitmap? = null,
        confidence: Int = if (detected) 90 else 0,
        cameraName: String? = null,
        activity: String = if (detected) "장난감이랑 놀고 있어요" else "",
    ) {
        val app = context.applicationContext
        val prev = load(app)
        var snapshotVer = prev.snapshotVersion
        if (snapshot != null) {
            snapshotFile(app).outputStream().use {
                snapshot.compress(Bitmap.CompressFormat.JPEG, 85, it)
            }
            snapshotVer = System.currentTimeMillis()
        }
        val next = prev.copy(
            detected = detected,
            lastSeenMillis = if (detected) System.currentTimeMillis() else prev.lastSeenMillis,
            confidence = confidence,
            cameraName = cameraName ?: prev.cameraName,
            snapshotVersion = snapshotVer,
            activity = activity,
            detectedSinceMillis = when {
                !detected -> 0L
                prev.detected && prev.detectedSinceMillis > 0 -> prev.detectedSinceMillis
                else -> System.currentTimeMillis()
            },
        )
        save(app, next)
        refreshSurfaces(app, next)
    }

    /** 반려동물 지금 상태 (Flutter 기록 탭 → 위젯·떠다니는 치즈). text가 비면 지운다. */
    suspend fun setPetStatus(context: Context, text: String, sinceMillis: Long, by: String, kind: String = "") {
        val app = context.applicationContext
        val prev = load(app)
        val nextMode = when {
            kind.isNotBlank() -> CatSceneRenderer.modeOf(kind).key
            text.isNotBlank() -> CatSceneRenderer.modeOf(text).key
            else -> prev.animMode
        }
        val next = prev.copy(petText = text, petSinceMillis = sinceMillis, petBy = by, animMode = nextMode)
        save(app, next)
        CatCamWidget().updateAll(app)
    }

    /** 설정 탭에서 치즈 동작 모드(놀기/잠자기/산책/병원)를 직접 바꾼다. */
    suspend fun setAnimMode(context: Context, mode: String) {
        val app = context.applicationContext
        CatSceneRenderer.ensurePartsLoaded(app)
        val prev = load(app)
        val normalized = CatSceneRenderer.modeOf(mode)
        var ver = prev.snapshotVersion
        if (prev.detected) {
            val frame = CatSceneRenderer.renderCatFrame(
                0L,
                prev.confidence.coerceAtLeast(95),
                prev.cameraName,
                normalized,
                skin = prev.catSkin,
                breed = prev.catBreed,
            )
            snapshotFile(app).outputStream().use { frame.compress(Bitmap.CompressFormat.JPEG, 85, it) }
            ver = System.currentTimeMillis()
        }
        val next = prev.copy(animMode = normalized.key, snapshotVersion = ver)
        save(app, next)
        CatCamWidget().updateAll(app)
        CatLiveUpdateNotifier.update(app, next)
    }

    /** 고양이 스킨(classic / nanobanana)을 바꾸고 위젯·알림을 갱신한다. */
    suspend fun setCatSkin(context: Context, skin: String) {
        val app = context.applicationContext
        CatSceneRenderer.ensurePartsLoaded(app)
        val prev = load(app)
        val norm = normalizeSkin(skin)
        var ver = prev.snapshotVersion
        if (prev.detected) {
            val frame = CatSceneRenderer.renderCatFrame(
                0L,
                prev.confidence.coerceAtLeast(95),
                prev.cameraName,
                CatSceneRenderer.modeOf(resolvedAnimMode(prev)),
                skin = norm,
                breed = prev.catBreed,
            )
            snapshotFile(app).outputStream().use { frame.compress(Bitmap.CompressFormat.JPEG, 85, it) }
            ver = System.currentTimeMillis()
        }
        val next = prev.copy(catSkin = norm, snapshotVersion = ver)
        save(app, next)
        CatCamWidget().updateAll(app)
        CatLiveUpdateNotifier.update(app, next)
    }

    /** 코드 벡터 고양이 품종을 바꾸고 위젯·알림을 갱신한다. */
    suspend fun setCatBreed(context: Context, breedId: String) {
        val app = context.applicationContext
        CatSceneRenderer.ensurePartsLoaded(app)
        val prev = load(app)
        val normBreed = normalizeBreed(breedId)
        var ver = prev.snapshotVersion
        if (prev.detected) {
            val frame = CatSceneRenderer.renderCatFrame(
                0L,
                prev.confidence.coerceAtLeast(95),
                prev.cameraName,
                CatSceneRenderer.modeOf(resolvedAnimMode(prev)),
                skin = prev.catSkin,
                breed = normBreed,
            )
            snapshotFile(app).outputStream().use { frame.compress(Bitmap.CompressFormat.JPEG, 85, it) }
            ver = System.currentTimeMillis()
        }
        val next = prev.copy(catBreed = normBreed, snapshotVersion = ver)
        save(app, next)
        CatCamWidget().updateAll(app)
        CatLiveUpdateNotifier.update(app, next)
    }

    suspend fun setLiveUpdateEnabled(context: Context, enabled: Boolean) {
        val app = context.applicationContext
        val next = load(app).copy(liveUpdateEnabled = enabled)
        save(app, next)
        refreshSurfaces(app, next)
    }

    /** 보는 폰(true) ↔ 카메라/미지정(false) 역할 전환. 카메라 폰일 때는 오버레이·잠금화면 알림·티커를 모두 끈다. */
    suspend fun setViewerMode(context: Context, viewer: Boolean) {
        val app = context.applicationContext
        val prev = load(app)
        if (prev.isViewerMode == viewer) {
            if (!viewer) {
                com.example.cat_cam.live.FloatingCatService.stop(app)
                CatLiveTickerService.stop(app)
                CatLiveUpdateNotifier.cancel(app)
            }
            return
        }
        val next = prev.copy(isViewerMode = viewer)
        save(app, next)
        refreshSurfaces(app, next)
    }

    suspend fun setAiDeveloperMode(context: Context, enabled: Boolean) {
        val app = context.applicationContext
        val prev = load(app)
        if (prev.aiDeveloperMode == enabled) return
        val next = prev.copy(aiDeveloperMode = enabled)
        save(app, next)
        refreshSurfaces(app, next)
    }

    suspend fun updateAiDetection(context: Context, detected: Boolean, mode: String) {
        val app = context.applicationContext
        val prev = load(app)
        val normMode = if (detected) CatSceneRenderer.modeOf(mode).key else "walk"
        if (prev.aiDetected == detected && prev.aiAnimMode == normMode) return
        val next = prev.copy(aiDetected = detected, aiAnimMode = normMode)
        save(app, next)
        refreshSurfaces(app, next)
    }

    fun resolvedAnimMode(s: CatStatus): String =
        if (s.aiDeveloperMode) {
            if (s.aiDetected) s.aiAnimMode else "walk"
        } else {
            s.animMode
        }

    private fun save(context: Context, s: CatStatus) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit {
            putBoolean(KEY_DETECTED, s.detected)
            putLong(KEY_LAST_SEEN, s.lastSeenMillis)
            putString(KEY_CAMERA, s.cameraName)
            putInt(KEY_CONFIDENCE, s.confidence)
            putBoolean(KEY_LIVE, s.liveUpdateEnabled)
            putLong(KEY_SNAPSHOT_VER, s.snapshotVersion)
            putString(KEY_ACTIVITY, s.activity)
            putLong(KEY_SINCE, s.detectedSinceMillis)
            putString(KEY_PET_TEXT, s.petText)
            putLong(KEY_PET_SINCE, s.petSinceMillis)
            putString(KEY_PET_BY, s.petBy)
            putString(KEY_ANIM_MODE, s.animMode)
            putString(KEY_CAT_SKIN, s.catSkin)
            putString(KEY_CAT_BREED, s.catBreed)
            putBoolean(KEY_VIEWER_MODE, s.isViewerMode)
            putBoolean(KEY_AI_DEV_MODE, s.aiDeveloperMode)
            putBoolean(KEY_AI_DETECTED, s.aiDetected)
            putString(KEY_AI_ANIM_MODE, s.aiAnimMode)
        }
        _state.value = s
    }

    private suspend fun refreshSurfaces(context: Context, s: CatStatus) {
        CatCamWidget().updateAll(context)
        if (!s.isViewerMode) {
            com.example.cat_cam.live.FloatingCatService.stop(context)
            CatLiveUpdateNotifier.cancel(context)
            CatLiveTickerService.stop(context)
            return
        }
        CatLiveUpdateNotifier.update(context, s)
        // 감지 중 + Live Update가 켜져 있을 때만 티커 서비스를 돌려서 위젯/알림을 계속 움직이게 한다.
        if (s.detected && s.liveUpdateEnabled) {
            CatLiveTickerService.start(context)
        } else {
            CatLiveTickerService.stop(context)
        }
    }
}
