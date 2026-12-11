package com.example.cat_cam.detect

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Matrix
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.example.cat_cam.data.CatStatusStore
// [보관] MediaPipe EfficientDet-Lite0 임포트
// import com.google.mediapipe.framework.image.BitmapImageBuilder
// import com.google.mediapipe.tasks.core.BaseOptions
// import com.google.mediapipe.tasks.vision.core.RunningMode
// import com.google.mediapipe.tasks.vision.objectdetector.ObjectDetector
import io.flutter.plugin.common.EventChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.webrtc.VideoFrame
import org.webrtc.VideoSink
import org.webrtc.VideoTrack
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.FloatBuffer
import java.util.Arrays
import java.util.Calendar
import java.util.Collections
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * 카메라(공기계) 모드 전용 온디바이스 고양이·강아지 감지기 (YOLOv10s ONNX, 640x640).
 *
 * - 1단계: 조명(빛) 변화에 둔감한 경량 움직임 필터(I420 Y 평면 기반 정규화 + 로컬 구조 대비 + 공간 응집)를 먼저 통과시킨다.
 * - 2단계: 실제 움직임이 감지된 동안(및 감지 후 일정 유지 시간)에만 YOLOv10s ONNX 추론을 수행해 발열·배터리를 줄인다.
 * - 바운딩 박스 중심점 이동량을 추적해 "놀이 중(play)" / "낮잠 중(sleep)" 행동을 자동 판별한다.
 */
object PetDetector : EventChannel.StreamHandler {
    private const val TAG = "PetDetector"

    // --- 현재 활성: YOLOv10s ONNX (약 27.8MB, FP32 — 구형 ARM CPU에서도 호환성·정확도 최상) ---
    private const val MODEL_URL =
        "https://huggingface.co/onnx-community/yolov10s/resolve/main/onnx/model.onnx"
    private const val MODEL_DIR = "models"
    private const val MODEL_FILENAME = "yolov10s.onnx"
    private const val MIN_VALID_BYTES = 25_000_000L
    private const val INPUT_SIZE = 640
    private const val SCORE_THRESHOLD = 0.30f
    private const val COCO_CAT_ID = 15
    private const val COCO_DOG_ID = 16

    /* [보관] 이전 MediaPipe EfficientDet-Lite0 (4.4MB) 설정
    private const val MP_MODEL_URL =
        "https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/int8/1/efficientdet_lite0.tflite"
    private const val MP_MODEL_FILENAME = "efficientdet_lite0.tflite"
    private const val MP_MIN_VALID_BYTES = 4_000_000L
    */

    // 1단계 움직임 필터 주기 (Y 평면 경량 검사) 및 2단계 YOLO 실행 주기/유지 시간
    private const val MOTION_CHECK_INTERVAL_MS = 250L
    private const val YOLO_INTERVAL_MS = 550L
    private const val MOTION_HOLD_MS = 8_000L
    // 반려동물이 박스에 잡힌 채 10분 동안 계속 안 움직이면 1회 깨어나 낮잠(sleep) 여부를 확인한다.
    private const val SLEEP_CHECK_DELAY_MS = 10 * 60 * 1000L
    private const val SLEEP_CHECK_WINDOW_MS = 6_000L
    private const val INITIAL_SCAN_MS = 3_000L
    private const val BEHAVIOR_HOLD_MS = 3 * 60 * 1000L
    private const val MAX_DAILY_VLM_CALLS = 30
    private const val PREFS_DAILY_QUOTA = "catcam_ai_daily_quota"
    private const val KEY_QUOTA_DATE = "date"
    private const val KEY_VLM_CALL_COUNT = "vlm_calls"
    private const val TARGET_LONG_SIDE = 640
    private const val SNAPSHOT_REPORT_INTERVAL_MS = 5_000L
    private const val CLEAR_DETECTED_AFTER_MS = 5_000L

    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { r ->
        Thread(r, "catcam-pet-detector").apply { isDaemon = true }
    }
    private val ioScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val busy = AtomicBoolean(false)
    @Volatile private var detectorReady = false
    @Volatile private var active = false
    @Volatile private var lastSampleMs = 0L
    @Volatile private var cameraName: String = "거실"

    private var eventSink: EventChannel.EventSink? = null
    private var lastStateEvent: Map<String, Any?>? = null

    private var attachedTrack: VideoTrack? = null
    private var attachedSink: VideoSink? = null

    // worker 스레드 전용 리소스 (재사용하여 GC 부담 최소화)
    private var ortEnv: OrtEnvironment? = null
    private var ortSession: OrtSession? = null
    private var ortInputName: String = "images"
    private val inputTensorArray = FloatArray(3 * INPUT_SIZE * INPUT_SIZE)
    private val pixelBuffer = IntArray(INPUT_SIZE * INPUT_SIZE)

    /* [보관] MediaPipe ObjectDetector 인스턴스
    private var mpDetector: ObjectDetector? = null
    */

    // 1단계 움직임 필터 상태 (worker 스레드 전용)
    private val motionFilter = IlluminationInvariantMotionFilter()
    @Volatile private var yoloActiveUntilMs = 0L
    private var lastYoloRunMs = 0L
    private var sleepCheckAtMs = 0L
    private var inSleepCheckWindow = false

    // 온디바이스 변화 게이트 (확실한 변화가 있을 때만 Gemini 호출)
    private var petPresentBefore = false
    private var vlmTriggerPending = false
    private var lastVlmCx = -1f
    private var lastVlmCy = -1f
    private var lastVlmAspect = 0f
    private var lastVlmSpeed = 0f

    // 3단계 Gemini 2.5 Flash-Lite 스토리보드 행동 분석기 (3x2 / 2x3 / 3x3)
    private val vlmAnalyzer = GeminiBehaviorAnalyzer(ioScope) { res ->
        onVlmBehaviorResult(res)
    }
    @Volatile private var vlmBehavior: String = ""
    @Volatile private var vlmBehaviorText: String = ""
    @Volatile private var vlmBehaviorUntilMs: Long = 0L
    @Volatile private var appContextRef: Context? = null
    @Volatile private var enforceDailyQuota: Boolean = false

    // 움직임 기반 자동 행동 추정 상태 (worker 스레드 전용, VLM 미설정 시 폴백)
    private var prevCenterX = -1f
    private var prevCenterY = -1f
    private var prevTrackMs = 0L
    private var smoothedSpeed = 0f // 초당 화면 비율 이동량
    private var stillSinceMs = 0L
    private var currentBehavior = "play" // "play" | "sleep"

    private var lastDetectedPetMs = 0L
    private var lastSnapshotSavedMs = 0L
    private var lastReportedBehavior = ""
    private var reportedDetected = false

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        lastStateEvent?.let { events?.success(it) }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun modelFile(context: Context): File =
        File(File(context.applicationContext.filesDir, MODEL_DIR), MODEL_FILENAME)

    fun isModelCached(context: Context): Boolean {
        val f = modelFile(context)
        return f.exists() && f.length() >= MIN_VALID_BYTES
    }

    /** 로컬 카메라 VideoTrack ID에 YOLO 감지기를 붙인다. 모델이 없으면 먼저 다운로드한다. */
    fun start(
        context: Context,
        trackId: String,
        camName: String?,
        geminiApiKey: String? = null,
        aiProxyUrl: String? = null,
        gridPreset: String? = null,
        enforceDailyQuota: Boolean = false,
    ) {
        val appContext = context.applicationContext
        appContextRef = appContext
        this.enforceDailyQuota = enforceDailyQuota
        if (!camName.isNullOrBlank()) cameraName = camName
        vlmAnalyzer.configure(geminiApiKey, aiProxyUrl, gridPreset, isProd = enforceDailyQuota)
        active = true
        detachTrackOnMain()

        val plugin = FlutterWebRTCPlugin.sharedSingleton
        val rawTrack = plugin?.getTrackForId(trackId, null) ?: plugin?.getLocalTrack(trackId)?.track
        val videoTrack = rawTrack as? VideoTrack
        if (videoTrack == null) {
            emitState("error", mapOf("message" to "카메라 영상 트랙을 찾지 못했어요 ($trackId)"))
            return
        }

        val sink = VideoSink { frame -> onVideoFrame(appContext, frame) }
        attachedTrack = videoTrack
        attachedSink = sink
        try {
            videoTrack.addSink(sink)
        } catch (e: Exception) {
            Log.e(TAG, "addSink failed", e)
            emitState("error", mapOf("message" to "영상 연결 실패: ${e.message}"))
            return
        }

        worker.execute {
            motionFilter.reset()
            vlmAnalyzer.reset()
            lastYoloRunMs = 0L
            sleepCheckAtMs = 0L
            inSleepCheckWindow = false
            petPresentBefore = false
            vlmTriggerPending = true
            lastVlmCx = -1f
            lastVlmCy = -1f
            lastVlmAspect = 0f
            lastVlmSpeed = 0f
            yoloActiveUntilMs = SystemClock.elapsedRealtime() + INITIAL_SCAN_MS
            ensureDetectorOnWorker(appContext)
        }
    }

    /** 테스트용 스토리보드 그리드 프리셋 전환 ("3x2" | "2x3" | "3x3"). */
    fun setVlmGridPreset(presetId: String) {
        worker.execute {
            vlmAnalyzer.setGridPreset(presetId)
        }
    }

    fun stop() {
        active = false
        yoloActiveUntilMs = 0L
        vlmBehavior = ""
        vlmBehaviorText = ""
        vlmBehaviorUntilMs = 0L
        detachTrackOnMain()
        worker.execute {
            motionFilter.reset()
            vlmAnalyzer.reset()
            lastYoloRunMs = 0L
            sleepCheckAtMs = 0L
            inSleepCheckWindow = false
            petPresentBefore = false
            vlmTriggerPending = false
        }
    }

    private fun onVlmBehaviorResult(res: GeminiBehaviorAnalyzer.VlmBehaviorResult) {
        if (!active) return
        val now = SystemClock.elapsedRealtime()
        vlmTriggerPending = false
        inSleepCheckWindow = false
        // 현재 유지 중인 행동 및 요약 문구와 모두 동일하면 중복 전송만 생략
        val stillValid = vlmBehavior == "sleep" || now <= vlmBehaviorUntilMs
        if (res.behavior == vlmBehavior && res.summary == vlmBehaviorText && stillValid) {
            return
        }
        vlmBehavior = res.behavior
        vlmBehaviorText = res.summary
        // 낮잠(sleep)은 3분 뒤 끊지 않고 움직임이 다시 생겨 깨어날 때까지 유지한다.
        vlmBehaviorUntilMs = if (res.behavior == "sleep") Long.MAX_VALUE else now + BEHAVIOR_HOLD_MS
        emitEvent(
            mapOf(
                "type" to "behavior",
                "behavior" to res.behavior,
                "behaviorText" to res.summary,
                "confidence" to res.confidence,
                "gridPreset" to res.gridPreset,
                "latencyMs" to res.latencyMs,
            ),
        )
    }

    private fun todayDateKey(): String {
        val cal = Calendar.getInstance()
        val y = cal.get(Calendar.YEAR)
        val m = cal.get(Calendar.MONTH) + 1
        val d = cal.get(Calendar.DAY_OF_MONTH)
        return "%04d-%02d-%02d".format(y, m, d)
    }

    @Synchronized
    private fun hasDailyBehaviorQuota(context: Context): Boolean {
        if (!enforceDailyQuota) return true
        val prefs = context.getSharedPreferences(PREFS_DAILY_QUOTA, Context.MODE_PRIVATE)
        val today = todayDateKey()
        if (prefs.getString(KEY_QUOTA_DATE, null) != today) return true
        return prefs.getInt(KEY_VLM_CALL_COUNT, 0) < MAX_DAILY_VLM_CALLS
    }

    @Synchronized
    private fun recordDailyVlmCall(context: Context): Boolean {
        if (!enforceDailyQuota) return true
        val prefs = context.getSharedPreferences(PREFS_DAILY_QUOTA, Context.MODE_PRIVATE)
        val today = todayDateKey()
        val sameDay = prefs.getString(KEY_QUOTA_DATE, null) == today
        val prevCalls = if (sameDay) prefs.getInt(KEY_VLM_CALL_COUNT, 0) else 0
        if (prevCalls >= MAX_DAILY_VLM_CALLS) return false
        prefs.edit()
            .putString(KEY_QUOTA_DATE, today)
            .putInt(KEY_VLM_CALL_COUNT, prevCalls + 1)
            .apply()
        return true
    }

    private fun detachTrackOnMain() {
        val runDetach = Runnable {
            val t = attachedTrack
            val s = attachedSink
            attachedTrack = null
            attachedSink = null
            if (t != null && s != null) {
                runCatching { t.removeSink(s) }
            }
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            runDetach.run()
        } else {
            mainHandler.post(runDetach)
        }
    }

    private fun ensureDetectorOnWorker(appContext: Context) {
        if (!active) return
        if (ortSession != null) {
            detectorReady = true
            yoloActiveUntilMs = SystemClock.elapsedRealtime() + INITIAL_SCAN_MS
            emitState("ready", mapOf("cached" to true, "sizeBytes" to modelFile(appContext).length()))
            return
        }

        val file = modelFile(appContext)
        val cachedBefore = file.exists() && file.length() >= MIN_VALID_BYTES
        if (!cachedBefore) {
            val ok = downloadModelOnWorker(file)
            if (!ok || !active) return
        }

        try {
            val env = OrtEnvironment.getEnvironment()
            val opts = OrtSession.SessionOptions().apply {
                val threads = (Runtime.getRuntime().availableProcessors() / 2).coerceIn(2, 4)
                setIntraOpNumThreads(threads)
                setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
                runCatching { addXnnpack(emptyMap()) }
            }
            val session = env.createSession(file.absolutePath, opts)
            ortEnv = env
            ortSession = session
            ortInputName = session.inputNames.firstOrNull() ?: "images"
            detectorReady = true
            yoloActiveUntilMs = SystemClock.elapsedRealtime() + INITIAL_SCAN_MS
            emitState(
                "ready",
                mapOf("cached" to cachedBefore, "sizeBytes" to file.length()),
            )
        } catch (t: Throwable) {
            Log.e(TAG, "YOLOv10s OrtSession init failed", t)
            detectorReady = false
            emitState("error", mapOf("message" to "YOLO 초기화 실패: ${t.javaClass.simpleName}"))
        }

        /* [보관] MediaPipe EfficientDet-Lite0 초기화 코드
        try {
            val baseOptions = BaseOptions.builder()
                .setModelAssetPath(file.absolutePath)
                .build()
            val options = ObjectDetector.ObjectDetectorOptions.builder()
                .setBaseOptions(baseOptions)
                .setRunningMode(RunningMode.IMAGE)
                .setCategoryAllowlist(listOf("cat", "dog"))
                .setScoreThreshold(0.35f)
                .setMaxResults(5)
                .build()
            mpDetector = ObjectDetector.createFromOptions(appContext, options)
            detectorReady = true
            emitState("ready", mapOf("cached" to cachedBefore, "sizeBytes" to file.length()))
        } catch (t: Throwable) {
            Log.e(TAG, "ObjectDetector init failed", t)
            detectorReady = false
            emitState("error", mapOf("message" to "AI 모델 초기화 실패: ${t.javaClass.simpleName}"))
        }
        */
    }

    private fun downloadModelOnWorker(dest: File): Boolean {
        dest.parentFile?.mkdirs()
        val tmp = File(dest.parentFile, "$MODEL_FILENAME.tmp")
        emitState("downloading", mapOf("progress" to 0))
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(MODEL_URL).openConnection() as HttpURLConnection).apply {
                connectTimeout = 15_000
                readTimeout = 30_000
                instanceFollowRedirects = true
                connect()
            }
            if (conn.responseCode !in 200..299) {
                emitState("error", mapOf("message" to "모델 다운로드 실패 (HTTP ${conn.responseCode})"))
                return false
            }
            val total = conn.contentLengthLong.takeIf { it > 0 } ?: 29_187_904L
            var downloaded = 0L
            var lastReportedPct = 0

            conn.inputStream.use { input ->
                FileOutputStream(tmp).use { out ->
                    val buf = ByteArray(32 * 1024)
                    while (active) {
                        val read = input.read(buf)
                        if (read < 0) break
                        out.write(buf, 0, read)
                        downloaded += read
                        val pct = ((downloaded * 100L) / total).toInt().coerceIn(0, 100)
                        if (pct - lastReportedPct >= 4 || pct == 100) {
                            lastReportedPct = pct
                            emitState("downloading", mapOf("progress" to pct))
                        }
                    }
                }
            }
            if (!active) {
                tmp.delete()
                return false
            }
            if (tmp.length() < MIN_VALID_BYTES) {
                tmp.delete()
                emitState("error", mapOf("message" to "다운로드된 YOLO 파일이 손상되었어요"))
                return false
            }
            if (dest.exists()) dest.delete()
            if (!tmp.renameTo(dest)) {
                tmp.copyTo(dest, overwrite = true)
                tmp.delete()
            }
            true
        } catch (e: Exception) {
            Log.e(TAG, "Model download failed", e)
            tmp.delete()
            emitState("error", mapOf("message" to "모델 다운로드 오류: ${e.message}"))
            false
        } finally {
            conn?.disconnect()
        }
    }

    private fun onVideoFrame(appContext: Context, videoFrame: VideoFrame) {
        if (!active || !detectorReady) return
        val now = SystemClock.elapsedRealtime()
        if (now - lastSampleMs < MOTION_CHECK_INTERVAL_MS) return
        if (!busy.compareAndSet(false, true)) return
        lastSampleMs = now

        videoFrame.retain()
        worker.execute {
            try {
                processFrameOnWorker(appContext, videoFrame)
            } catch (t: Throwable) {
                Log.w(TAG, "Frame detect error", t)
            } finally {
                videoFrame.release()
                busy.set(false)
            }
        }
    }

    private fun processFrameOnWorker(appContext: Context, videoFrame: VideoFrame) {
        val env = ortEnv ?: return
        val session = ortSession ?: return
        if (!active) return

        val i420 = videoFrame.buffer.toI420() ?: return
        val bitmap: Bitmap?
        try {
            val now = SystemClock.elapsedRealtime()
            val motionDetected = motionFilter.process(i420)
            if (motionDetected) {
                yoloActiveUntilMs = maxOf(yoloActiveUntilMs, now + MOTION_HOLD_MS)
                // 움직임이 다시 생기면 예약된 10분 낮잠 확인 타이머는 리셋
                sleepCheckAtMs = 0L
                inSleepCheckWindow = false
                // 낮잠 중이었는데 움직임이 생겼다면 깨어난 것 → 새 행동 판별 트리거
                if (vlmBehavior == "sleep") {
                    vlmTriggerPending = true
                }
            } else if (sleepCheckAtMs > 0L && now >= sleepCheckAtMs) {
                // 반려동물이 박스에 잡힌 채 10분 동안 전혀 안 움직인 경우: 1회 깨어나 낮잠(sleep) 여부를 확인
                sleepCheckAtMs = 0L
                inSleepCheckWindow = true
                vlmTriggerPending = true
                yoloActiveUntilMs = maxOf(yoloActiveUntilMs, now + SLEEP_CHECK_WINDOW_MS)
            }

            // 움직임 감지(또는 감지 후 유지/10분 낮잠 확인 구간)가 아니거나 YOLO 최소 실행 간격 미만이면 추론 생략
            // (YOLO가 쉬는 동안에는 이벤트를 새로 쏘지 않으므로, 마지막 바운딩 박스가 화면에 그대로 유지된다.)
            if (now > yoloActiveUntilMs || now - lastYoloRunMs < YOLO_INTERVAL_MS) {
                return
            }
            lastYoloRunMs = now
            bitmap = i420ToBitmap(i420, videoFrame.rotation)
        } finally {
            i420.release()
        }
        if (bitmap == null) return

        val srcW = bitmap.width
        val srcH = bitmap.height

        // YOLOv10 전처리: 긴 변을 640에 맞춰 비율 유지 리사이즈 후 좌상단 배치 + 우측/하단 0 패딩 (RGB 0..1)
        val scale = INPUT_SIZE.toFloat() / maxOf(srcW, srcH).toFloat()
        val newW = (srcW * scale).roundToInt().coerceIn(1, INPUT_SIZE)
        val newH = (srcH * scale).roundToInt().coerceIn(1, INPUT_SIZE)
        val resized = if (newW == srcW && newH == srcH) {
            bitmap
        } else {
            Bitmap.createScaledBitmap(bitmap, newW, newH, true)
        }

        val t0 = SystemClock.elapsedRealtime()
        Arrays.fill(inputTensorArray, 0f)
        resized.getPixels(pixelBuffer, 0, newW, 0, 0, newW, newH)
        if (resized !== bitmap) resized.recycle()

        val plane = INPUT_SIZE * INPUT_SIZE
        val inv255 = 1f / 255f
        var pIdx = 0
        for (y in 0 until newH) {
            val rowOffset = y * INPUT_SIZE
            for (x in 0 until newW) {
                val px = pixelBuffer[pIdx++]
                val dst = rowOffset + x
                inputTensorArray[dst] = ((px shr 16) and 0xFF) * inv255
                inputTensorArray[plane + dst] = ((px shr 8) and 0xFF) * inv255
                inputTensorArray[plane * 2 + dst] = (px and 0xFF) * inv255
            }
        }

        val boxes = ArrayList<Map<String, Any>>(6)
        var bestLabel = "cat"
        var bestScore = 0
        var bestCx = -1f
        var bestCy = -1f
        var bestAspect = 1f

        val shape = longArrayOf(1, 3, INPUT_SIZE.toLong(), INPUT_SIZE.toLong())
        OnnxTensor.createTensor(env, FloatBuffer.wrap(inputTensorArray), shape).use { inputTensor ->
            session.run(Collections.singletonMap(ortInputName, inputTensor)).use { results ->
                val outTensor = results[0] as OnnxTensor
                val fb = outTensor.floatBuffer
                val count = fb.remaining() / 6
                val basePos = fb.position()

                for (i in 0 until count) {
                    val off = basePos + i * 6
                    val score = fb.get(off + 4)
                    if (score < SCORE_THRESHOLD) continue
                    val clsId = fb.get(off + 5).roundToInt()
                    val label = when (clsId) {
                        COCO_CAT_ID -> "cat"
                        COCO_DOG_ID -> "dog"
                        else -> continue
                    }

                    val xmin = fb.get(off)
                    val ymin = fb.get(off + 1)
                    val xmax = fb.get(off + 2)
                    val ymax = fb.get(off + 3)

                    val l = (xmin / newW.toFloat()).coerceIn(0f, 1f)
                    val t = (ymin / newH.toFloat()).coerceIn(0f, 1f)
                    val r = (xmax / newW.toFloat()).coerceIn(0f, 1f)
                    val b = (ymax / newH.toFloat()).coerceIn(0f, 1f)
                    if (r - l < 0.02f || b - t < 0.02f) continue

                    val scorePct = (score * 100f).roundToInt().coerceIn(0, 100)
                    boxes.add(
                        mapOf(
                            "label" to label,
                            "score" to scorePct,
                            "l" to l.toDouble(),
                            "t" to t.toDouble(),
                            "r" to r.toDouble(),
                            "b" to b.toDouble(),
                        ),
                    )
                    if (scorePct > bestScore) {
                        bestScore = scorePct
                        bestLabel = label
                        bestCx = (l + r) * 0.5f
                        bestCy = (t + b) * 0.5f
                        bestAspect = ((r - l) / (b - t).coerceAtLeast(0.01f)).coerceIn(0.2f, 5f)
                    }
                }
            }
        }
        val inferenceMs = SystemClock.elapsedRealtime() - t0

        /* [보관] MediaPipe 프레임 추론 코드
        val mpImage = BitmapImageBuilder(bitmap).build()
        val mpResult = mpDetector.detect(mpImage)
        mpImage.close()
        */

        val now = SystemClock.elapsedRealtime()
        var effectiveBehavior = ""
        var behaviorText = ""
        var handedBitmapToStore = false

        if (boxes.isNotEmpty()) {
            // 온디바이스 속도/자세 추적은 항상 갱신해 확실한 변화 감지 게이트에 활용한다.
            val localBehaviorText = updateBehaviorOnWorker(now, bestCx, bestCy)

            // 3단계: Gemini 2.5 Flash-Lite 스토리보드 분석
            // 반려동물이 감지되는 동안 25초 쿨타임 간격으로 호출 (정식 prod는 일 30회 제한, 테스트 dev는 무제한).
            if (vlmAnalyzer.isConfigured) {
                if (hasDailyBehaviorQuota(appContext)) {
                    val dispatched = vlmAnalyzer.onPetFrame(bitmap, now)
                    if (dispatched) {
                        recordDailyVlmCall(appContext)
                        vlmTriggerPending = false
                        lastVlmCx = bestCx
                        lastVlmCy = bestCy
                        lastVlmAspect = bestAspect
                        lastVlmSpeed = smoothedSpeed
                    }
                }
                if (vlmBehavior.isNotEmpty() && (vlmBehavior == "sleep" || now <= vlmBehaviorUntilMs)) {
                    effectiveBehavior = vlmBehavior
                    behaviorText = vlmBehaviorText
                }
            } else {
                behaviorText = localBehaviorText
                effectiveBehavior = currentBehavior
            }
            petPresentBefore = true
            lastDetectedPetMs = now
            // 아직 낮잠(sleep) 상태가 아닌데 반려동물이 화면에 있다면, 움직임이 멈춘 뒤 10분 시점에 1회 낮잠 확인 예약
            if (effectiveBehavior != "sleep" && sleepCheckAtMs == 0L) {
                sleepCheckAtMs = now + SLEEP_CHECK_DELAY_MS
            } else if (effectiveBehavior == "sleep") {
                sleepCheckAtMs = 0L
            }
            val reportMode = effectiveBehavior.ifEmpty { currentBehavior }
            val behaviorChanged = reportMode != lastReportedBehavior
            if (!reportedDetected || behaviorChanged || now - lastSnapshotSavedMs >= SNAPSHOT_REPORT_INTERVAL_MS) {
                reportedDetected = true
                lastSnapshotSavedMs = now
                lastReportedBehavior = reportMode
                handedBitmapToStore = true
                val petWord = if (bestLabel == "dog") "강아지가" else "고양이가"
                val activityText = when (reportMode) {
                    "sleep" -> "$petWord 한자리에서 낮잠 자고 있어요"
                    "eat" -> "$petWord 밥·간식을 먹고 있어요"
                    "groom" -> "$petWord 그루밍하고 있어요"
                    "home" -> "$petWord 편하게 쉬고 있어요"
                    "bath" -> "$petWord 목욕하고 있어요"
                    else -> "$petWord 활발하게 움직이며 놀고 있어요"
                }
                val conf = bestScore
                val cam = cameraName
                val mode = reportMode
                ioScope.launch {
                    runCatching {
                        if (CatStatusStore.load(appContext).isViewerMode) {
                            CatStatusStore.setAnimMode(appContext, mode)
                            CatStatusStore.reportDetection(
                                appContext,
                                detected = true,
                                snapshot = bitmap,
                                confidence = conf,
                                cameraName = cam,
                                activity = activityText,
                            )
                        }
                    }
                }
            }
        } else {
            prevTrackMs = 0L
            petPresentBefore = false
            vlmTriggerPending = false
            sleepCheckAtMs = 0L
            inSleepCheckWindow = false
            // 고양이가 화면 밖으로 나가고 일정 시간 지나면 낮잠 유지 상태도 해제
            if (vlmBehavior == "sleep" && now - lastDetectedPetMs >= CLEAR_DETECTED_AFTER_MS) {
                vlmBehavior = ""
                vlmBehaviorText = ""
                vlmBehaviorUntilMs = 0L
            }
            if (reportedDetected && now - lastDetectedPetMs >= CLEAR_DETECTED_AFTER_MS) {
                reportedDetected = false
                val cam = cameraName
                ioScope.launch {
                    runCatching {
                        if (CatStatusStore.load(appContext).isViewerMode) {
                            CatStatusStore.reportDetection(
                                appContext,
                                detected = false,
                                cameraName = cam,
                            )
                        }
                    }
                }
            }
        }

        if (!handedBitmapToStore) {
            bitmap.recycle()
        }

        emitEvent(
            mapOf(
                "type" to "detections",
                "frameW" to srcW,
                "frameH" to srcH,
                "inferenceMs" to inferenceMs,
                "behavior" to effectiveBehavior,
                "behaviorText" to behaviorText,
                "boxes" to boxes,
            ),
        )
    }

    /**
     * 감지된 반려동물의 중심 좌표 이동 속도를 추적해 "놀이 중(play)" vs "낮잠 중(sleep)"을 판별한다.
     * - 4초 이상 한자리에서 거의 움직이지 않으면 -> 낮잠 중(sleep)
     * - 움직임이 커지면 즉시 -> 놀이 중(play)
     */
    private fun updateBehaviorOnWorker(nowMs: Long, cx: Float, cy: Float): String {
        if (prevTrackMs > 0L && nowMs > prevTrackMs) {
            val dtSec = ((nowMs - prevTrackMs) / 1000f).coerceAtLeast(0.1f)
            val dist = hypot((cx - prevCenterX).toDouble(), (cy - prevCenterY).toDouble()).toFloat()
            val instSpeed = (dist / dtSec).coerceAtMost(2f)
            smoothedSpeed = smoothedSpeed * 0.6f + instSpeed * 0.4f

            if (smoothedSpeed < 0.025f) {
                if (stillSinceMs == 0L) stillSinceMs = nowMs
                if (nowMs - stillSinceMs >= 4_000L) {
                    currentBehavior = "sleep"
                }
            } else if (smoothedSpeed > 0.045f) {
                stillSinceMs = 0L
                currentBehavior = "play"
            }
        } else {
            stillSinceMs = nowMs
        }
        prevCenterX = cx
        prevCenterY = cy
        prevTrackMs = nowMs
        return if (currentBehavior == "sleep") "낮잠 중" else "놀이 중"
    }

    /**
     * WebRTC I420 버퍼를 파일 저장 없이 바로 회전 보정 ARGB Bitmap(장변 ~640px)으로 변환한다.
     */
    private fun i420ToBitmap(i420: VideoFrame.I420Buffer, rotation: Int): Bitmap? {
        val rawW = i420.width
        val rawH = i420.height
        if (rawW <= 0 || rawH <= 0) return null

        val step = maxOf(1, maxOf(rawW, rawH) / TARGET_LONG_SIDE)
        val outW = rawW / step
        val outH = rawH / step
        if (outW <= 0 || outH <= 0) return null

        val yBuf = i420.dataY
        val uBuf = i420.dataU
        val vBuf = i420.dataV
        val strideY = i420.strideY
        val strideU = i420.strideU
        val strideV = i420.strideV
        val yBase = yBuf.position()
        val uBase = uBuf.position()
        val vBase = vBuf.position()

        val pixels = IntArray(outW * outH)
        var idx = 0
        for (oy in 0 until outH) {
            val sy = oy * step
            val yRow = yBase + sy * strideY
            val uvRow = sy shr 1
            val uRow = uBase + uvRow * strideU
            val vRow = vBase + uvRow * strideV
            for (ox in 0 until outW) {
                val sx = ox * step
                val yVal = (yBuf.get(yRow + sx).toInt() and 0xFF) - 16
                val uvCol = sx shr 1
                val uVal = (uBuf.get(uRow + uvCol).toInt() and 0xFF) - 128
                val vVal = (vBuf.get(vRow + uvCol).toInt() and 0xFF) - 128

                val c = if (yVal < 0) 0 else yVal * 298
                val r = ((c + 409 * vVal + 128) shr 8).coerceIn(0, 255)
                val g = ((c - 100 * uVal - 208 * vVal + 128) shr 8).coerceIn(0, 255)
                val b = ((c + 516 * uVal + 128) shr 8).coerceIn(0, 255)
                pixels[idx++] = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
            }
        }

        var bmp = Bitmap.createBitmap(pixels, outW, outH, Bitmap.Config.ARGB_8888)
        if (rotation != 0) {
            val rotated = Bitmap.createBitmap(
                bmp,
                0,
                0,
                outW,
                outH,
                Matrix().apply { postRotate(rotation.toFloat()) },
                false,
            )
            if (rotated !== bmp) bmp.recycle()
            bmp = rotated
        }
        return bmp
    }

    /**
     * 조명(빛) 변화에 둔감한 경량 움직임 필터 (worker 스레드 전용, 64x48 Y 평면 그리드).
     *
     * 1) 셀당 2x2 블록 평균으로 카메라 센서 노이즈 완화
     * 2) 프레임 전역 평균·표준편차 정규화((Y - mean) / std)로 전체 밝기·자동노출(AE) 변화 제거
     * 3) 3x3 로컬 평균 차분(고주파 구조 잔차)으로 완만한 햇빛 이동·그림자 변화 제거
     * 4) 8-이웃 공간 응집 필터로 점 단위 깜빡임 제거 + 급격한 전등 온/오프 충격 시 배경 빠른 적응
     */
    private class IlluminationInvariantMotionFilter {
        companion object {
            private const val GRID_W = 64
            private const val GRID_H = 48
            private const val GRID_SIZE = GRID_W * GRID_H
            private const val INTERIOR_COUNT = (GRID_W - 2) * (GRID_H - 2)

            private const val MIN_STD = 14f
            private const val NORM_DIFF_THRESHOLD = 0.45f
            private const val STRUCT_DIFF_THRESHOLD = 0.28f
            private const val MIN_NEIGHBORS = 2
            private const val MIN_COHERENT_CELLS = 12

            // 전등 스위치 On/Off 등 급격한 전역 조명 충격 판정 기준
            private const val LIGHT_SHOCK_MEAN_DELTA = 18f
            private const val LIGHT_SHOCK_COVERAGE_RATIO = 0.35f

            private const val ALPHA_IDLE = 0.12f
            private const val ALPHA_MOTION = 0.03f
            private const val ALPHA_LIGHT_SHOCK = 0.50f
        }

        private val rawY = FloatArray(GRID_SIZE)
        private val normY = FloatArray(GRID_SIZE)
        private val structY = FloatArray(GRID_SIZE)
        private val bgNorm = FloatArray(GRID_SIZE)
        private val bgStruct = FloatArray(GRID_SIZE)
        private val changed = ByteArray(GRID_SIZE)

        private var initialized = false
        private var lastW = 0
        private var lastH = 0
        private var prevMean = 0f

        fun reset() {
            initialized = false
            lastW = 0
            lastH = 0
            prevMean = 0f
        }

        fun process(i420: VideoFrame.I420Buffer): Boolean {
            val w = i420.width
            val h = i420.height
            if (w < GRID_W || h < GRID_H) return false

            if (w != lastW || h != lastH) {
                initialized = false
                lastW = w
                lastH = h
            }

            val yBuf = i420.dataY
            val strideY = i420.strideY
            val yBase = yBuf.position()

            // 1) 64x48 블록 평균 다운샘플링 (셀당 2x2 샘플 평균)
            var sum = 0.0
            var idx = 0
            for (gy in 0 until GRID_H) {
                val y0 = (gy * h) / GRID_H
                val y1 = (((gy + 1) * h) / GRID_H - 1).coerceAtLeast(y0)
                val sy0 = y0 + ((y1 - y0) shr 2)
                val sy1 = y0 + (((y1 - y0) * 3) shr 2)
                val row0 = yBase + sy0 * strideY
                val row1 = yBase + sy1 * strideY

                for (gx in 0 until GRID_W) {
                    val x0 = (gx * w) / GRID_W
                    val x1 = (((gx + 1) * w) / GRID_W - 1).coerceAtLeast(x0)
                    val sx0 = x0 + ((x1 - x0) shr 2)
                    val sx1 = x0 + (((x1 - x0) * 3) shr 2)

                    val p00 = yBuf.get(row0 + sx0).toInt() and 0xFF
                    val p01 = yBuf.get(row0 + sx1).toInt() and 0xFF
                    val p10 = yBuf.get(row1 + sx0).toInt() and 0xFF
                    val p11 = yBuf.get(row1 + sx1).toInt() and 0xFF
                    val avg = (p00 + p01 + p10 + p11) * 0.25f
                    rawY[idx++] = avg
                    sum += avg
                }
            }

            // 2) 전역 평균·표준편차 정규화 (전체 밝기/게인 변화 제거)
            val mean = (sum / GRID_SIZE).toFloat()
            var varSum = 0.0
            for (i in 0 until GRID_SIZE) {
                val d = rawY[i] - mean
                varSum += d * d
            }
            val std = maxOf(MIN_STD, sqrt((varSum / GRID_SIZE).toFloat()))
            val invStd = 1f / std
            for (i in 0 until GRID_SIZE) {
                normY[i] = ((rawY[i] - mean) * invStd).coerceIn(-3.5f, 3.5f)
            }

            // 3) 3x3 로컬 평균 차분 (국소 고주파 구조 특징 — 완만한 빛/그림자 변화 제거)
            Arrays.fill(structY, 0f)
            for (gy in 1 until GRID_H - 1) {
                val rPrev = (gy - 1) * GRID_W
                val rCur = gy * GRID_W
                val rNext = (gy + 1) * GRID_W
                for (gx in 1 until GRID_W - 1) {
                    val localSum =
                        normY[rPrev + gx - 1] + normY[rPrev + gx] + normY[rPrev + gx + 1] +
                        normY[rCur + gx - 1] + normY[rCur + gx] + normY[rCur + gx + 1] +
                        normY[rNext + gx - 1] + normY[rNext + gx] + normY[rNext + gx + 1]
                    structY[rCur + gx] = normY[rCur + gx] - (localSum / 9f)
                }
            }

            if (!initialized) {
                System.arraycopy(normY, 0, bgNorm, 0, GRID_SIZE)
                System.arraycopy(structY, 0, bgStruct, 0, GRID_SIZE)
                prevMean = mean
                initialized = true
                return false
            }

            // 4) 배경 대비 변화 셀 마킹 (정규화 밝기 + 로컬 구조 둘 다 변해야 변화로 인정)
            Arrays.fill(changed, 0.toByte())
            for (gy in 1 until GRID_H - 1) {
                val rCur = gy * GRID_W
                for (gx in 1 until GRID_W - 1) {
                    val i = rCur + gx
                    if (abs(structY[i] - bgStruct[i]) > STRUCT_DIFF_THRESHOLD &&
                        abs(normY[i] - bgNorm[i]) > NORM_DIFF_THRESHOLD
                    ) {
                        changed[i] = 1
                    }
                }
            }

            // 5) 3x3 8-이웃 공간 응집 필터 (단독 노이즈 픽셀 제거)
            var coherentCount = 0
            for (gy in 1 until GRID_H - 1) {
                val rPrev = (gy - 1) * GRID_W
                val rCur = gy * GRID_W
                val rNext = (gy + 1) * GRID_W
                for (gx in 1 until GRID_W - 1) {
                    if (changed[rCur + gx].toInt() == 0) continue
                    val neighbors =
                        changed[rPrev + gx - 1] + changed[rPrev + gx] + changed[rPrev + gx + 1] +
                        changed[rCur + gx - 1] + changed[rCur + gx + 1] +
                        changed[rNext + gx - 1] + changed[rNext + gx] + changed[rNext + gx + 1]
                    if (neighbors >= MIN_NEIGHBORS) {
                        coherentCount++
                    }
                }
            }

            val meanDelta = abs(mean - prevMean)
            prevMean = mean
            val coverageRatio = coherentCount.toFloat() / INTERIOR_COUNT.toFloat()

            // 급격한 전등 On/Off 등으로 프레임 전체가 동시에 변한 경우 움직임 대신 배경을 빠르게 재적응
            val isLightShock =
                meanDelta >= LIGHT_SHOCK_MEAN_DELTA && coverageRatio >= LIGHT_SHOCK_COVERAGE_RATIO
            val motionDetected = !isLightShock && coherentCount >= MIN_COHERENT_CELLS

            val alpha = when {
                isLightShock -> ALPHA_LIGHT_SHOCK
                motionDetected -> ALPHA_MOTION
                else -> ALPHA_IDLE
            }
            val oneMinusAlpha = 1f - alpha
            for (i in 0 until GRID_SIZE) {
                bgNorm[i] = bgNorm[i] * oneMinusAlpha + normY[i] * alpha
                bgStruct[i] = bgStruct[i] * oneMinusAlpha + structY[i] * alpha
            }

            return motionDetected
        }
    }

    private fun emitState(state: String, extra: Map<String, Any?> = emptyMap()) {
        val payload = HashMap<String, Any?>(extra.size + 2).apply {
            put("type", "state")
            put("state", state)
            putAll(extra)
        }
        lastStateEvent = payload
        emitEvent(payload)
    }

    private fun emitEvent(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
        }
    }
}
