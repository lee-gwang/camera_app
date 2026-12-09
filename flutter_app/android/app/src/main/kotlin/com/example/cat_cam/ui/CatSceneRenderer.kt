package com.example.cat_cam.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import androidx.core.graphics.PathParser
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 목업(cat_widget_mockup.html)의 CSS @keyframes를 순수 Kotlin 함수로 옮긴 "포즈 한 장" 렌더러.
 *
 * [com.example.cat_cam.ui.AnimatedCatScene]은 Compose 애니메이션으로 앱 화면 안에서 매끄럽게
 * 움직이지만, 위젯(RemoteViews)·알림은 이미지 한 장만 박아넣을 수 있어 그렇게 못 그린다.
 * 대신 [CatLiveTickerService]가 이 렌더러로 0.7~1초 간격 "다음 포즈" 비트맵을 새로 그려서
 * 위젯/알림에 밀어넣으면, 배민라이더 아이콘처럼 프레임 전환으로 움직이는 것처럼 보인다.
 */
object CatSceneRenderer {
    private const val FUR = 0xFFFFA940.toInt()
    private const val FUR_DARK = 0xFFDF7E1B.toInt()
    private const val CREAM = 0xFFFFF5E6.toInt()
    private const val PINK = 0xFFFF95A8.toInt()
    private const val INK = 0xFF151B24.toInt()
    private const val TOY = 0xFF59A5FF.toInt()
    private const val TOY2 = 0xFF3182F6.toInt()

    fun renderCatFrame(
        elapsedMs: Long,
        confidence: Int,
        cameraLabel: String,
        scale: Float = 2f,
    ): Bitmap {
        val bmp = Bitmap.createBitmap((WIDTH * scale).toInt(), (HEIGHT * scale).toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(scale, scale)
        drawScene(c, Paint(Paint.ANTI_ALIAS_FLAG), elapsedMs, confidence, cameraLabel)
        return bmp
    }

    /** 장면 기준 크기 (320x160). */
    const val WIDTH = 320f
    const val HEIGHT = 160f

    /** 배경 없는 오버레이(떠다니는 치즈) 전용 크기: 고양이 + 낚싯대 + 털실 공만 딱 맞게 담는다. */
    const val OVERLAY_WIDTH = 236f
    const val OVERLAY_HEIGHT = 136f

    /**
     * 안드로이드 '다른 앱 위에 표시' 전용:
     * 네모난 방 배경·바닥·스캔라인·감지 박스·글자 없이 투명 배경 위에
     * 치즈 고양이와 낚싯대 장난감, 털실 공만 깔끔하게 그린다.
     */
    fun drawCharacterOnly(c: Canvas, p: Paint, elapsedMs: Long) {
        p.reset()
        p.isAntiAlias = true

        val tail = pingPong(elapsedMs, 1600, -8f, 14f)
        val wand = pingPong(elapsedMs, 2400, -9f, 13f)
        val pupilX = pingPong(elapsedMs, 2400, -1.5f, 1.5f)
        val pupilY = pingPong(elapsedMs, 2400, -1f, -2f)
        val ballX = pingPong(elapsedMs, 5000, 246f, 268f)
        val ballSpin = pingPong(elapsedMs, 5000, 0f, 200f)
        val paw = keyframes(
            elapsedMs, 2400,
            intArrayOf(0, 720, 1080, 1320, 1560, 1920, 2400),
            floatArrayOf(0f, 0f, -62f, -48f, -70f, 0f, 0f),
        )
        val head = keyframes(
            elapsedMs, 2400,
            intArrayOf(0, 1080, 1560, 2400),
            floatArrayOf(0f, -7f, -7f, 0f),
        )
        val wiggle = keyframes(
            elapsedMs, 2400,
            intArrayOf(0, 720, 960, 1680, 2400),
            floatArrayOf(0f, 0f, -3f, -3f, 0f),
        )

        c.save()
        // 원래 320x160 좌표에서 고양이·장난감 영역(x: 48..284, y: 20..156)을 (0,0)으로 당긴다.
        c.translate(-48f, -20f)

        // 발 아래 은은한 그림자만 남겨 공중에 붕 뜨지 않게 접지감 부여
        p.color = Color.argb(42, 25, 31, 40)
        c.drawOval(RectF(102f, 140f, 232f, 151f), p)
        c.drawOval(RectF(ballX - 9f, 143f, ballX + 9f, 149f), p)

        // 낚싯대 손잡이 + 짧은 줄 + 깃털 장난감 (창 위쪽에서 잘리지 않도록 안에서 완결)
        c.save()
        c.rotate(wand, 62f, 30f)
        stroke(c, p, "M56,28 L68,38", 0xFF8B95A1.toInt(), 3.2f)
        p.color = 0xFF3182F6.toInt()
        c.drawCircle(56f, 28f, 2.8f, p)
        p.color = Color.argb(210, 180, 190, 205)
        p.strokeWidth = 1.3f
        c.drawLine(68f, 38f, 72f, 58f, p)
        c.save()
        c.translate(72f, 62f)
        oval(c, p, -5f, 6f, 4f, 10.5f, 0xFFFF7E95.toInt(), 20f)
        oval(c, p, 5f, 6f, 4f, 10.5f, TOY, -20f)
        oval(c, p, 0f, 7.5f, 3.5f, 11.5f, 0xFFFFC247.toInt())
        p.color = 0xFFFFC247.toInt()
        c.drawCircle(0f, -1f, 3.8f, p)
        c.restore()
        c.restore()

        // 털실 공
        c.save()
        c.translate(ballX, 145f)
        c.rotate(ballSpin)
        p.color = TOY
        c.drawCircle(0f, -9f, 9f, p)
        stroke(c, p, "M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1", 0xFF2563EB.toInt(), 1.4f)
        c.restore()

        // 꼬리
        c.save()
        c.rotate(tail, 208f, 128f)
        fill(c, p, "M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z", FUR)
        c.restore()

        // 몸통·엉덩이
        c.save()
        c.translate(0f, wiggle)
        p.color = FUR; c.drawOval(RectF(128f, 94f, 216f, 146f), p)
        stroke(c, p, "M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0", FUR_DARK, 3f)
        p.color = FUR; c.drawOval(RectF(182f, 134f, 210f, 146f), p)
        p.color = CREAM; c.drawOval(RectF(137f, 134f, 159f, 146f), p)
        c.restore()

        // 앞발 휘두르기
        c.save()
        c.rotate(paw, 128f, 112f)
        p.color = FUR; c.drawRoundRect(RectF(120f, 108f, 135f, 142f), 7.5f, 7.5f, p)
        p.color = CREAM; c.drawOval(RectF(118.5f, 134f, 136.5f, 146f), p)
        c.restore()

        // 머리
        c.save()
        c.rotate(head, 122f, 100f)
        fill(c, p, "M100,78 L104,52 L120,70 Z", FUR); fill(c, p, "M104,72 L106,59 L114,68 Z", PINK)
        fill(c, p, "M134,70 L148,52 L148,78 Z", FUR); fill(c, p, "M138,68 L146,59 L145,72 Z", PINK)
        p.color = FUR; c.drawOval(RectF(94f, 65f, 154f, 115f), p)
        stroke(c, p, "M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10", FUR_DARK, 3f)
        p.color = CREAM; c.drawOval(RectF(111f, 92f, 137f, 110f), p)
        p.color = INK
        c.drawOval(RectF(106f, 81f, 118f, 95f), p); c.drawOval(RectF(130f, 81f, 142f, 95f), p)
        p.color = Color.WHITE
        c.drawCircle(110f + pupilX, 85f + pupilY, 2.2f, p)
        c.drawCircle(134f + pupilX, 85f + pupilY, 2.2f, p)
        fill(c, p, "M121,97 h6 l-3,3 z", 0xFFFF7A90.toInt())
        stroke(c, p, "M124,100 q-3,5 -7,3 M124,100 q3,5 7,3", INK, 1.4f)
        p.color = Color.argb(140, 255, 159, 178)
        c.drawOval(RectF(98f, 95f, 108f, 101f), p); c.drawOval(RectF(140f, 95f, 150f, 101f), p)
        stroke(c, p, "M96,96 h-11 M96,100 l-10,3 M152,96 h11 M152,100 l10,3", Color.argb(220, 120, 130, 145), 1.1f)
        c.restore()

        c.restore()
    }

    /**
     * 장면 한 장을 [c]에 320x160 좌표계로 그린다 (호출하는 쪽에서 scale 해서 맞춘다).
     * 떠다니는 고양이 창([com.example.cat_cam.live.FloatingCatService])은 매 프레임 이걸 바로 그린다.
     */
    fun drawScene(c: Canvas, p: Paint, elapsedMs: Long, confidence: Int, cameraLabel: String) {
        val w = WIDTH
        val h = HEIGHT
        p.reset(); p.isAntiAlias = true

        // 목업 CSS @keyframes와 동일한 구간/값으로 포즈 계산
        val tail = pingPong(elapsedMs, 1600, -8f, 14f)
        val wand = pingPong(elapsedMs, 2400, -10f, 16f)
        val pupilX = pingPong(elapsedMs, 2400, -1.5f, 1.5f)
        val pupilY = pingPong(elapsedMs, 2400, -1f, -2f)
        val ballX = pingPong(elapsedMs, 5000, 262f, 296f)
        val ballSpin = pingPong(elapsedMs, 5000, 0f, 240f)
        val paw = keyframes(
            elapsedMs, 2400,
            intArrayOf(0, 720, 1080, 1320, 1560, 1920, 2400),
            floatArrayOf(0f, 0f, -62f, -48f, -70f, 0f, 0f),
        )
        val head = keyframes(
            elapsedMs, 2400,
            intArrayOf(0, 1080, 1560, 2400),
            floatArrayOf(0f, -7f, -7f, 0f),
        )
        val wiggle = keyframes(
            elapsedMs, 2400,
            intArrayOf(0, 720, 960, 1680, 2400),
            floatArrayOf(0f, 0f, -3f, -3f, 0f),
        )

        // 방 배경 (토스 다크 슬레이트)
        p.shader = LinearGradient(0f, 0f, 0f, h, 0xFF242D3B.toInt(), 0xFF181F29.toInt(), Shader.TileMode.CLAMP)
        c.drawRect(0f, 0f, w, h, p)
        p.shader = null
        fill(c, p, "M230,0 L300,0 L260,110 L190,110 Z", Color.argb(15, 255, 255, 255))
        p.color = INK; c.drawRect(0f, 138f, w, h, p)
        p.color = Color.argb(64, 0, 0, 0); c.drawOval(RectF(95f, 140f, 235f, 152f), p)

        // 낚싯대 장난감
        c.save(); c.rotate(wand, 70f, -6f)
        p.color = Color.argb(204, 255, 250, 243); p.strokeWidth = 1.2f
        c.drawLine(70f, -6f, 70f, 52f, p)
        c.save(); c.translate(70f, 56f)
        oval(c, p, -5f, 6f, 4f, 11f, 0xFFFF8FAB.toInt(), 20f)
        oval(c, p, 5f, 6f, 4f, 11f, TOY, -20f)
        oval(c, p, 0f, 8f, 3.5f, 12f, TOY2)
        p.color = TOY2; c.drawCircle(0f, -1f, 4f, p)
        c.restore(); c.restore()

        // 털실 공
        c.save(); c.translate(ballX, 146f); c.rotate(ballSpin)
        p.color = TOY; c.drawCircle(0f, -9f, 9f, p)
        stroke(c, p, "M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1", 0xFF3D8FC9.toInt(), 1.3f)
        c.restore()

        // 꼬리
        c.save(); c.rotate(tail, 208f, 128f)
        fill(c, p, "M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z", FUR)
        c.restore()

        // 몸통·엉덩이 (wiggle)
        c.save(); c.translate(0f, wiggle)
        p.color = FUR; c.drawOval(RectF(128f, 94f, 216f, 146f), p)
        stroke(c, p, "M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0", FUR_DARK, 3f)
        p.color = FUR; c.drawOval(RectF(182f, 134f, 210f, 146f), p)
        p.color = CREAM; c.drawOval(RectF(137f, 134f, 159f, 146f), p)
        c.restore()

        // 앞발 휘두르기
        c.save(); c.rotate(paw, 128f, 112f)
        p.color = FUR; c.drawRoundRect(RectF(120f, 108f, 135f, 142f), 7.5f, 7.5f, p)
        p.color = CREAM; c.drawOval(RectF(118.5f, 134f, 136.5f, 146f), p)
        c.restore()

        // 머리 (고개 돌리기 + 눈동자)
        c.save(); c.rotate(head, 122f, 100f)
        fill(c, p, "M100,78 L104,52 L120,70 Z", FUR); fill(c, p, "M104,72 L106,59 L114,68 Z", PINK)
        fill(c, p, "M134,70 L148,52 L148,78 Z", FUR); fill(c, p, "M138,68 L146,59 L145,72 Z", PINK)
        p.color = FUR; c.drawOval(RectF(94f, 65f, 154f, 115f), p)
        stroke(c, p, "M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10", FUR_DARK, 3f)
        p.color = CREAM; c.drawOval(RectF(111f, 92f, 137f, 110f), p)
        p.color = INK
        c.drawOval(RectF(106f, 81f, 118f, 95f), p); c.drawOval(RectF(130f, 81f, 142f, 95f), p)
        p.color = Color.WHITE
        c.drawCircle(110f + pupilX, 85f + pupilY, 2.2f, p)
        c.drawCircle(134f + pupilX, 85f + pupilY, 2.2f, p)
        fill(c, p, "M121,97 h6 l-3,3 z", 0xFFFF7A90.toInt())
        stroke(c, p, "M124,100 q-3,5 -7,3 M124,100 q3,5 7,3", INK, 1.4f)
        p.color = Color.argb(140, 255, 159, 178)
        c.drawOval(RectF(98f, 95f, 108f, 101f), p); c.drawOval(RectF(140f, 95f, 150f, 101f), p)
        stroke(c, p, "M96,96 h-12 M96,100 l-11,3 M152,96 h12 M152,100 l11,3", Color.argb(204, 255, 250, 243), 1f)
        c.restore()

        // 스캔라인
        p.color = Color.argb(9, 255, 255, 255)
        var y = 0f
        while (y < h) { c.drawRect(0f, y, w, y + 1f, p); y += 3f }

        // 노란 감지 박스 + 라벨
        val box = RectF(w * 0.31f, h * 0.22f, w * 0.75f, h * 0.94f)
        p.style = Paint.Style.STROKE; p.strokeWidth = 1.5f; p.color = TOY2
        c.drawRoundRect(box, 4f, 4f, p)
        p.style = Paint.Style.FILL; p.textSize = 10f; p.isFakeBoldText = true
        val label = "고양이 $confidence%"
        val lw = p.measureText(label) + 10f
        c.drawRoundRect(RectF(box.left - 0.75f, box.top - 14f, box.left - 0.75f + lw, box.top), 3f, 3f, p)
        p.color = Color.WHITE; c.drawText(label, box.left + 4.25f, box.top - 3.5f, p)
        p.isFakeBoldText = false

        // OSD
        p.color = Color.argb(191, 255, 255, 255); p.textSize = 9f
        c.drawText("CAM 01 · $cameraLabel", 8f, 15f, p)
        val ts = SimpleDateFormat("yyyy.MM.dd HH:mm:ss", Locale.KOREA).format(Date())
        c.drawText(ts, w - 8f - p.measureText(ts), 15f, p)
    }

    /** CSS 50% 지점에서 꺾여 되돌아오는 ease-in-out 왕복(Reverse) 애니메이션을 흉내낸다. */
    private fun pingPong(elapsedMs: Long, periodMs: Int, from: Float, to: Float): Float {
        val half = periodMs / 2
        val cycle = elapsedMs % periodMs
        val frac = if (cycle < half) cycle.toFloat() / half else (periodMs - cycle).toFloat() / half
        return from + (to - from) * smooth(frac)
    }

    /** CSS @keyframes 목록을 선형 보간으로 흉내낸다. times는 0부터 periodMs까지, 처음·끝 값은 보통 같다. */
    private fun keyframes(elapsedMs: Long, periodMs: Int, times: IntArray, values: FloatArray): Float {
        val t = (elapsedMs % periodMs).toInt()
        for (i in 0 until times.size - 1) {
            val t0 = times[i]; val t1 = times[i + 1]
            if (t in t0..t1) {
                val frac = if (t1 == t0) 0f else (t - t0).toFloat() / (t1 - t0)
                return values[i] + (values[i + 1] - values[i]) * smooth(frac)
            }
        }
        return values.last()
    }

    private fun smooth(x: Float): Float {
        val c = x.coerceIn(0f, 1f)
        return c * c * (3f - 2f * c)
    }

    /** 매 프레임 그리는 떠다니는 창을 위해 SVG 경로 파싱 결과를 재사용한다. */
    private val pathCache = java.util.concurrent.ConcurrentHashMap<String, android.graphics.Path>()
    private fun path(d: String) = pathCache.getOrPut(d) { PathParser.createPathFromPathData(d) }

    private fun fill(c: Canvas, p: Paint, d: String, color: Int) {
        p.style = Paint.Style.FILL; p.color = color
        c.drawPath(path(d), p)
    }

    private fun stroke(c: Canvas, p: Paint, d: String, color: Int, width: Float) {
        p.style = Paint.Style.STROKE; p.color = color; p.strokeWidth = width; p.strokeCap = Paint.Cap.ROUND
        c.drawPath(path(d), p)
        p.style = Paint.Style.FILL
    }

    private fun oval(c: Canvas, p: Paint, cx: Float, cy: Float, rx: Float, ry: Float, color: Int, rot: Float = 0f) {
        c.save(); c.rotate(rot)
        p.style = Paint.Style.FILL; p.color = color
        c.drawOval(RectF(cx - rx, cy - ry, cx + rx, cy + ry), p)
        c.restore()
    }
}
