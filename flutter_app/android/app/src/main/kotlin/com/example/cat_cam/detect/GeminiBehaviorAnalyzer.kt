package com.example.cat_cam.detect

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.os.SystemClock
import android.util.Base64
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.atomic.AtomicBoolean

/**
 * YOLO로 반려동물이 감지됐을 때 연속 프레임을 스토리보드(3x2 / 2x3 / 3x3) 1장으로 합쳐
 * Gemini 2.5 Flash-Lite에 보내 세부 행동을 판별한다.
 */
class GeminiBehaviorAnalyzer(
    private val ioScope: CoroutineScope,
    private val onResult: (VlmBehaviorResult) -> Unit,
) {
    companion object {
        private const val TAG = "GeminiBehaviorAnalyzer"
        // gemini-2.5-flash-lite는 신규 API 키에서 404(종료) 반환 → 최신 Flash-Lite 별칭 사용
        private const val MODEL_NAME = "gemini-flash-lite-latest"
        private const val GEMINI_BASE_URL =
            "https://generativelanguage.googleapis.com/v1beta/models/$MODEL_NAME:generateContent"

        private const val PROD_ANALYZE_INTERVAL_MS = 25_000L
        private const val MAX_BUFFER_AGE_MS = 12_000L
        private const val JPEG_QUALITY = 80
        private const val MIN_CONFIDENCE = 45

        private val ALLOWED_BEHAVIORS = setOf("play", "sleep", "eat", "groom", "home", "bath")

        fun defaultKoreanLabel(behavior: String): String = when (behavior) {
            "play" -> "놀이 중"
            "sleep" -> "낮잠 중"
            "eat" -> "식사 중"
            "groom" -> "그루밍 중"
            "home" -> "휴식 중"
            "bath" -> "목욕 중"
            else -> ""
        }
    }

    enum class GridPreset(
        val id: String,
        val cols: Int,
        val rows: Int,
        val cellWidth: Int,
        val cellHeight: Int,
        val sampleIntervalMs: Long,
    ) {
        /** 기본 추천: 6프레임(가로 3 x 세로 2, ~4초) — 셀 해상도·토큰 효율 균형 최상 */
        GRID_3X2("3x2", cols = 3, rows = 2, cellWidth = 320, cellHeight = 240, sampleIntervalMs = 700L),

        /** 세로 거치 카메라용: 6프레임(가로 2 x 세로 3, ~4초) */
        GRID_2X3("2x3", cols = 2, rows = 3, cellWidth = 240, cellHeight = 320, sampleIntervalMs = 700L),

        /** 긴 행동 테스트용: 9프레임(가로 3 x 세로 3, ~6초) */
        GRID_3X3("3x3", cols = 3, rows = 3, cellWidth = 288, cellHeight = 216, sampleIntervalMs = 650L);

        val frameCount: Int get() = cols * rows
        val sheetWidth: Int get() = cols * cellWidth
        val sheetHeight: Int get() = rows * cellHeight

        companion object {
            fun fromId(raw: String?): GridPreset = when (raw?.trim()?.lowercase()) {
                "2x3" -> GRID_2X3
                "3x3" -> GRID_3X3
                else -> GRID_3X2
            }
        }
    }

    data class VlmBehaviorResult(
        val behavior: String,
        val confidence: Int,
        val summary: String,
        val gridPreset: String,
        val latencyMs: Long,
    )

    private val inFlight = AtomicBoolean(false)
    private val frameBuffer = ArrayList<Bitmap>(9)

    @Volatile private var apiKey: String = ""
    @Volatile private var proxyUrl: String = ""
    @Volatile private var enforceProdCooldown: Boolean = false
    @Volatile var gridPreset: GridPreset = GridPreset.GRID_3X2
        private set

    private var lastSampledMs = 0L
    private var lastAnalyzeRequestedMs = 0L

    val isConfigured: Boolean
        get() = apiKey.isNotBlank() || proxyUrl.isNotBlank()

    fun configure(geminiApiKey: String?, aiProxyUrl: String?, presetId: String?, isProd: Boolean = false) {
        apiKey = geminiApiKey?.trim().orEmpty()
        proxyUrl = aiProxyUrl?.trim().orEmpty()
        enforceProdCooldown = isProd
        if (!presetId.isNullOrBlank()) {
            setGridPreset(presetId)
        }
    }

    fun setGridPreset(presetId: String) {
        val next = GridPreset.fromId(presetId)
        if (next != gridPreset) {
            gridPreset = next
            clearBuffer()
        }
    }

    fun reset() {
        clearBuffer()
        lastSampledMs = 0L
        lastAnalyzeRequestedMs = 0L
    }

    /**
     * worker 스레드에서 호출.
     * YOLO가 반려동물을 감지한 프레임을 버퍼에 모았다가 preset 개수(6장 또는 9장)가 차면
     * 비동기로 스토리보드 JPEG를 만들어 Gemini 2.5 Flash-Lite에 분석을 요청한다.
     * 실제로 Gemini API 요청이 발송되었으면 true를 반환한다.
     */
    fun onPetFrame(frameBitmap: Bitmap, nowMs: Long): Boolean {
        if (!isConfigured) return false

        val preset = gridPreset

        // 직전 샘플과 너무 오래 떨어져 있으면 이전 시퀀스는 비우고 새로 시작
        if (frameBuffer.isNotEmpty() && nowMs - lastSampledMs > MAX_BUFFER_AGE_MS) {
            clearBuffer()
        }

        // 요청 진행 중이거나 정식(prod) 쿨다운(25초) 중이면 대기 (테스트 dev는 쿨다운 없음)
        val cooldownMs = if (enforceProdCooldown) PROD_ANALYZE_INTERVAL_MS else 0L
        if (inFlight.get() || (cooldownMs > 0L && lastAnalyzeRequestedMs > 0L && nowMs - lastAnalyzeRequestedMs < cooldownMs)) {
            return false
        }

        if (frameBuffer.isNotEmpty() && nowMs - lastSampledMs < preset.sampleIntervalMs) {
            return false
        }

        val thumb = createCenterCroppedThumbnail(frameBitmap, preset.cellWidth, preset.cellHeight)
        frameBuffer.add(thumb)
        lastSampledMs = nowMs

        if (frameBuffer.size < preset.frameCount) {
            return false
        }

        // 목표 프레임 수 도달 → 스냅샷 목록을 넘기고 버퍼 초기화
        val batch = ArrayList(frameBuffer)
        frameBuffer.clear()
        lastAnalyzeRequestedMs = nowMs

        if (!inFlight.compareAndSet(false, true)) {
            batch.forEach { it.recycle() }
            return false
        }

        val activePreset = preset
        val activeApiKey = apiKey
        val activeProxyUrl = proxyUrl
        ioScope.launch(Dispatchers.IO) {
            val t0 = SystemClock.elapsedRealtime()
            try {
                val jpegBytes = buildStoryboardJpeg(batch, activePreset)
                val parsed = callGemini(jpegBytes, activePreset, activeApiKey, activeProxyUrl)
                if (parsed != null) {
                    val latency = SystemClock.elapsedRealtime() - t0
                    Log.i(
                        TAG,
                        "VLM ok [${activePreset.id}] ${parsed.behavior} (${parsed.confidence}%) " +
                            "'${parsed.summary}' in ${latency}ms",
                    )
                    onResult(parsed.copy(latencyMs = latency))
                }
            } catch (t: Throwable) {
                Log.w(TAG, "VLM behavior analysis failed (${activePreset.id})", t)
            } finally {
                batch.forEach { if (!it.isRecycled) it.recycle() }
                inFlight.set(false)
            }
        }
        return true
    }

    private fun clearBuffer() {
        for (bmp in frameBuffer) {
            if (!bmp.isRecycled) bmp.recycle()
        }
        frameBuffer.clear()
    }

    private fun createCenterCroppedThumbnail(src: Bitmap, targetW: Int, targetH: Int): Bitmap {
        val out = Bitmap.createBitmap(targetW, targetH, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val srcRatio = src.width.toFloat() / src.height.toFloat().coerceAtLeast(1f)
        val dstRatio = targetW.toFloat() / targetH.toFloat()

        val srcRect = if (srcRatio > dstRatio) {
            val cropW = (src.height * dstRatio).toInt().coerceIn(1, src.width)
            val left = (src.width - cropW) / 2
            Rect(left, 0, left + cropW, src.height)
        } else {
            val cropH = (src.width / dstRatio).toInt().coerceIn(1, src.height)
            val top = (src.height - cropH) / 2
            Rect(0, top, src.width, top + cropH)
        }
        val dstRect = Rect(0, 0, targetW, targetH)
        val paint = Paint(Paint.FILTER_BITMAP_FLAG)
        canvas.drawBitmap(src, srcRect, dstRect, paint)
        return out
    }

    private fun buildStoryboardJpeg(frames: List<Bitmap>, preset: GridPreset): ByteArray {
        val sheet = Bitmap.createBitmap(preset.sheetWidth, preset.sheetHeight, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(sheet)
        canvas.drawColor(Color.BLACK)

        val imgPaint = Paint(Paint.FILTER_BITMAP_FLAG)
        val badgeBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(170, 0, 0, 0)
            style = Paint.Style.FILL
        }
        val badgeTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 18f
            isFakeBoldText = true
        }
        val dividerPaint = Paint().apply {
            color = Color.argb(140, 255, 255, 255)
            strokeWidth = 2f
        }

        val count = minOf(frames.size, preset.frameCount)
        for (i in 0 until count) {
            val col = i % preset.cols
            val row = i / preset.cols
            val left = col * preset.cellWidth.toFloat()
            val top = row * preset.cellHeight.toFloat()

            canvas.drawBitmap(frames[i], left, top, imgPaint)

            // 시간 순서 표기(#1 ~ #N)
            val badgeRect = RectF(left + 6f, top + 6f, left + 42f, top + 30f)
            canvas.drawRoundRect(badgeRect, 6f, 6f, badgeBgPaint)
            canvas.drawText("#${i + 1}", left + 12f, top + 24f, badgeTextPaint)
        }

        // 셀 경계선
        for (c in 1 until preset.cols) {
            val x = c * preset.cellWidth.toFloat()
            canvas.drawLine(x, 0f, x, preset.sheetHeight.toFloat(), dividerPaint)
        }
        for (r in 1 until preset.rows) {
            val y = r * preset.cellHeight.toFloat()
            canvas.drawLine(0f, y, preset.sheetWidth.toFloat(), y, dividerPaint)
        }

        val out = ByteArrayOutputStream(48 * 1024)
        try {
            sheet.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, out)
            return out.toByteArray()
        } finally {
            sheet.recycle()
        }
    }

    private fun callGemini(
        jpegBytes: ByteArray,
        preset: GridPreset,
        activeApiKey: String,
        activeProxyUrl: String,
    ): VlmBehaviorResult? {
        val base64Image = Base64.encodeToString(jpegBytes, Base64.NO_WRAP)
        val prompt = buildString {
            append("You are analyzing a ${preset.cols}x${preset.rows} chronological storyboard ")
            append("(#1 to #${preset.frameCount}, left-to-right, top-to-bottom) from a home pet camera. ")
            append("Identify the pet's specific behavior (e.g. climbing cat tree, running on cat wheel, zoomies, ")
            append("head tilt, scratching post, kneading, yawning, watching outside, chasing toy, play-fighting, ")
            append("mutual grooming, self-grooming, eating/drinking, curling up to sleep, vomiting/hairball, bathing, resting). ")
            append("Map it to the closest animation key in 'behavior': ")
            append("play (active movement: zoomies, running on cat wheel, climbing cat tree, jumping, chasing toy, scratching, play-fighting), ")
            append("sleep (sleeping, napping, eyes closed curled up or loafing asleep), ")
            append("eat (eating food or drinking water from a bowl), ")
            append("groom (licking fur or paws, washing face, self-grooming or mutual grooming), ")
            append("home (calm awake resting: sitting on cat tree/perch, watching window, head tilt, kneading, yawning, calm alert, or other calm/unusual behavior), ")
            append("bath (being bathed or wet fur with towel), ")
            append("none (no pet visible at all). ")
            append("Put the SPECIFIC natural Korean description in 'summary' (<=16 chars, e.g. '캣타워 올라가는 중!', '캣휠 달리는 중!', '고개 갸웃거리는 중', '우다다 질주 중!', '창밖 구경 중', '하품하는 중', '스크래처 긁는 중', '꿀잠 자는 중 zZ'). ")
            append("Reply ONLY with JSON: ")
            append("{\"behavior\":\"<one_key>\",\"confidence\":<0-100>,\"summary\":\"<specific Korean phrase <=16 chars>\"}")
        }

        val endpoint = if (activeProxyUrl.isNotBlank()) {
            activeProxyUrl
        } else {
            "$GEMINI_BASE_URL?key=$activeApiKey"
        }

        val requestJson = JSONObject().apply {
            if (activeProxyUrl.isNotBlank()) {
                put("model", MODEL_NAME)
                put("grid", preset.id)
            }
            put(
                "contents",
                JSONArray().put(
                    JSONObject().put(
                        "parts",
                        JSONArray()
                            .put(JSONObject().put("text", prompt))
                            .put(
                                JSONObject().put(
                                    "inline_data",
                                    JSONObject()
                                        .put("mime_type", "image/jpeg")
                                        .put("data", base64Image),
                                ),
                            ),
                    ),
                ),
            )
            put(
                "generationConfig",
                JSONObject()
                    .put("temperature", 0.1)
                    .put("maxOutputTokens", 96)
                    .put("responseMimeType", "application/json"),
            )
        }

        var conn: HttpURLConnection? = null
        try {
            conn = (URL(endpoint).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 10_000
                readTimeout = 15_000
                doOutput = true
                setRequestProperty("Content-Type", "application/json; charset=utf-8")
            }
            conn.outputStream.use { os ->
                os.write(requestJson.toString().toByteArray(Charsets.UTF_8))
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val body = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
            if (code !in 200..299) {
                Log.w(TAG, "Gemini HTTP $code: ${body.take(240)}")
                return null
            }
            return parseGeminiResponse(body, preset.id)
        } finally {
            conn?.disconnect()
        }
    }

    private fun parseGeminiResponse(rawBody: String, presetId: String): VlmBehaviorResult? {
        val root = JSONObject(rawBody)
        // 프록시가 바로 {"behavior":...}를 주거나, Gemini 표준 candidates[0].content.parts[0].text를 줄 수 있음
        val payloadObj = if (root.has("behavior")) {
            root
        } else {
            val text = root
                .optJSONArray("candidates")
                ?.optJSONObject(0)
                ?.optJSONObject("content")
                ?.optJSONArray("parts")
                ?.optJSONObject(0)
                ?.optString("text")
                ?.trim()
                .orEmpty()
            if (text.isEmpty()) return null
            val cleaned = text
                .removePrefix("```json")
                .removePrefix("```")
                .removeSuffix("```")
                .trim()
            val start = cleaned.indexOf('{')
            val end = cleaned.lastIndexOf('}')
            if (start < 0 || end <= start) return null
            JSONObject(cleaned.substring(start, end + 1))
        }

        val behavior = payloadObj.optString("behavior").trim().lowercase()
        if (behavior !in ALLOWED_BEHAVIORS) return null
        val confidence = payloadObj.optInt("confidence", 70).coerceIn(0, 100)
        if (confidence < MIN_CONFIDENCE) return null

        val summary = payloadObj.optString("summary").trim()
            .ifEmpty { defaultKoreanLabel(behavior) }

        return VlmBehaviorResult(
            behavior = behavior,
            confidence = confidence,
            summary = summary,
            gridPreset = presetId,
            latencyMs = 0L,
        )
    }
}
