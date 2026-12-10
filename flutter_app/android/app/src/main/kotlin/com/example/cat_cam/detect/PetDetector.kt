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
import java.util.Collections
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.hypot
import kotlin.math.roundToInt

/**
 * 카메라(공기계) 모드 전용 온디바이스 고양이·강아지 감지기 (YOLOv10s ONNX, 640x640).
 *
 * - 기존 4.4MB MediaPipe EfficientDet-Lite0(320x320, mAP ~25.7) 코드는 아래에 주석으로 보관하고,
 *   인식률이 약 2배 높은 YOLOv10s(640x640, End-to-End NMS-free, mAP ~46.3)로 동작한다.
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

    private const val FRAME_INTERVAL_MS = 550L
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

    // 움직임 기반 자동 행동 추정 상태 (worker 스레드 전용)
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
    fun start(context: Context, trackId: String, camName: String?) {
        val appContext = context.applicationContext
        if (!camName.isNullOrBlank()) cameraName = camName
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
            ensureDetectorOnWorker(appContext)
        }
    }

    fun stop() {
        active = false
        detachTrackOnMain()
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
        if (now - lastSampleMs < FRAME_INTERVAL_MS) return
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

        val bitmap = videoFrameToBitmap(videoFrame) ?: return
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
        var behaviorText = ""
        var handedBitmapToStore = false

        if (boxes.isNotEmpty()) {
            behaviorText = updateBehaviorOnWorker(now, bestCx, bestCy)
            lastDetectedPetMs = now
            val behaviorChanged = currentBehavior != lastReportedBehavior
            if (!reportedDetected || behaviorChanged || now - lastSnapshotSavedMs >= SNAPSHOT_REPORT_INTERVAL_MS) {
                reportedDetected = true
                lastSnapshotSavedMs = now
                lastReportedBehavior = currentBehavior
                handedBitmapToStore = true
                val petWord = if (bestLabel == "dog") "강아지가" else "고양이가"
                val activityText = if (currentBehavior == "sleep") {
                    "$petWord 한자리에서 낮잠 자고 있어요"
                } else {
                    "$petWord 활발하게 움직이며 놀고 있어요"
                }
                val conf = bestScore
                val cam = cameraName
                val mode = currentBehavior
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
                "behavior" to currentBehavior,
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
     * WebRTC VideoFrame(I420)을 파일 저장 없이 바로 회전 보정 ARGB Bitmap(장변 ~640px)으로 변환한다.
     */
    private fun videoFrameToBitmap(videoFrame: VideoFrame): Bitmap? {
        val rotation = videoFrame.rotation
        val i420 = videoFrame.buffer.toI420() ?: return null
        try {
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
        } finally {
            i420.release()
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
