package com.example.cat_cam.ui

import android.graphics.Canvas as AndroidCanvas
import android.graphics.Color as AndroidColor
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.core.graphics.PathParser
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private const val FUR = 0xFFFFA940.toInt()
private const val FUR_DARK = 0xFFDF7E1B.toInt()
private const val CREAM = 0xFFFFF5E6.toInt()
private const val PINK = 0xFFFF95A8.toInt()
private const val INK = 0xFF151B24.toInt()
private const val TOY = 0xFF59A5FF.toInt()
private const val TOY2 = 0xFF3182F6.toInt()

/**
 * 목업(cat_widget_mockup.html)의 CSS @keyframes(tail/paw/head/wand/pupil/ball/wiggle)를
 * 그대로 Compose 애니메이션으로 옮긴, 진짜로 움직이는 "라이브" 고양이 캠 화면.
 *
 * 위젯·알림 썸네일은 RemoteViews/Notification 비트맵이라 연속 애니메이션이 불가능하지만
 * (OS가 지원 안 함), 앱을 열었을 때 보이는 이 화면은 실시간으로 움직인다.
 */
@Composable
fun AnimatedCatScene(
    modifier: Modifier = Modifier,
    confidence: Int = 98,
    cameraLabel: String = "거실",
) {
    val infinite = rememberInfiniteTransition(label = "cat_scene")

    // tail: -8deg <-> 14deg, 1.6s 왕복 (ease-in-out 50% 대칭이라 Reverse로 정확히 재현됨)
    val tail by infinite.animateFloat(
        -8f, 14f,
        infiniteRepeatable(tween(800, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "tail",
    )
    // wand(낚싯대): -10deg <-> 16deg, 2.4s 왕복
    val wand by infinite.animateFloat(
        -10f, 16f,
        infiniteRepeatable(tween(1200, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "wand",
    )
    // pupil(눈동자): 2.4s 왕복
    val pupilX by infinite.animateFloat(
        -1.5f, 1.5f,
        infiniteRepeatable(tween(1200, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "pupilX",
    )
    val pupilY by infinite.animateFloat(
        -1f, -2f,
        infiniteRepeatable(tween(1200, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "pupilY",
    )
    // 털실 공: 5s 왕구르기 + 스핀
    val ballX by infinite.animateFloat(
        262f, 296f,
        infiniteRepeatable(tween(2500, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "ballX",
    )
    val ballSpin by infinite.animateFloat(
        0f, 240f,
        infiniteRepeatable(tween(2500, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "ballSpin",
    )
    // paw(앞발 휘두르기): 0%,30%,100%=0 / 45%=-62 / 55%=-48 / 65%=-70 / 80%=0, 2.4s
    val paw by infinite.animateFloat(
        0f, 0f,
        infiniteRepeatable(
            keyframes {
                durationMillis = 2400
                0f at 0
                0f at 720
                -62f at 1080
                -48f at 1320
                -70f at 1560
                0f at 1920
                0f at 2400
            },
            RepeatMode.Restart,
        ),
        label = "paw",
    )
    // head(고개 돌리기): 0%,100%=0 / 45%,65%=-7deg, 2.4s
    val head by infinite.animateFloat(
        0f, 0f,
        infiniteRepeatable(
            keyframes {
                durationMillis = 2400
                0f at 0
                -7f at 1080
                -7f at 1560
                0f at 2400
            },
            RepeatMode.Restart,
        ),
        label = "head",
    )
    // rear wiggle(엉덩이 씰룩): 0%,30%,100%=0 / 40%,70%=-3dp, 2.4s
    val wiggle by infinite.animateFloat(
        0f, 0f,
        infiniteRepeatable(
            keyframes {
                durationMillis = 2400
                0f at 0
                0f at 720
                -3f at 960
                -3f at 1680
                0f at 2400
            },
            RepeatMode.Restart,
        ),
        label = "wiggle",
    )

    // OSD 시계 (1초마다 갱신)
    val nowMillis = remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            nowMillis.longValue = System.currentTimeMillis()
            delay(1000)
        }
    }

    Canvas(modifier) {
        drawIntoCanvas { drawScopeCanvas ->
            val c: AndroidCanvas = drawScopeCanvas.nativeCanvas
            val w = 320f
            val h = 160f
            val scale = minOf(size.width / w, size.height / h)

            c.save()
            c.translate((size.width - w * scale) / 2f, (size.height - h * scale) / 2f)
            c.scale(scale, scale)

            val p = Paint(Paint.ANTI_ALIAS_FLAG)

            // 방 배경 (토스 다크 슬레이트)
            p.shader = LinearGradient(0f, 0f, 0f, h, 0xFF242D3B.toInt(), 0xFF181F29.toInt(), Shader.TileMode.CLAMP)
            c.drawRect(0f, 0f, w, h, p)
            p.shader = null
            fill(c, p, "M230,0 L300,0 L260,110 L190,110 Z", AndroidColor.argb(15, 255, 255, 255))
            p.color = INK; c.drawRect(0f, 138f, w, h, p)
            p.color = AndroidColor.argb(64, 0, 0, 0); c.drawOval(RectF(95f, 140f, 235f, 152f), p)

            // 낚싯대 장난감
            c.save(); c.rotate(wand, 70f, -6f)
            p.color = AndroidColor.argb(204, 255, 250, 243); p.strokeWidth = 1.2f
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
            p.color = AndroidColor.WHITE
            c.drawCircle(110f + pupilX, 85f + pupilY, 2.2f, p)
            c.drawCircle(134f + pupilX, 85f + pupilY, 2.2f, p)
            fill(c, p, "M121,97 h6 l-3,3 z", 0xFFFF7A90.toInt())
            stroke(c, p, "M124,100 q-3,5 -7,3 M124,100 q3,5 7,3", INK, 1.4f)
            p.color = AndroidColor.argb(140, 255, 159, 178)
            c.drawOval(RectF(98f, 95f, 108f, 101f), p); c.drawOval(RectF(140f, 95f, 150f, 101f), p)
            stroke(c, p, "M96,96 h-12 M96,100 l-11,3 M152,96 h12 M152,100 l11,3", AndroidColor.argb(204, 255, 250, 243), 1f)
            c.restore()

            // 스캔라인
            p.color = AndroidColor.argb(9, 255, 255, 255)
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
            p.color = AndroidColor.WHITE; c.drawText(label, box.left + 4.25f, box.top - 3.5f, p)
            p.isFakeBoldText = false

            // OSD (좌: 카메라명, 우: 실시간 시계)
            p.color = AndroidColor.argb(191, 255, 255, 255); p.textSize = 9f
            c.drawText("CAM 01 · $cameraLabel", 8f, 15f, p)
            val ts = SimpleDateFormat("yyyy.MM.dd HH:mm:ss", Locale.KOREA).format(Date(nowMillis.longValue))
            c.drawText(ts, w - 8f - p.measureText(ts), 15f, p)

            c.restore()
        }
    }
}

private fun fill(c: AndroidCanvas, p: Paint, d: String, color: Int) {
    p.style = Paint.Style.FILL; p.color = color
    c.drawPath(PathParser.createPathFromPathData(d), p)
}

private fun stroke(c: AndroidCanvas, p: Paint, d: String, color: Int, width: Float) {
    p.style = Paint.Style.STROKE; p.color = color; p.strokeWidth = width; p.strokeCap = Paint.Cap.ROUND
    c.drawPath(PathParser.createPathFromPathData(d), p)
    p.style = Paint.Style.FILL
}

private fun oval(c: AndroidCanvas, p: Paint, cx: Float, cy: Float, rx: Float, ry: Float, color: Int, rot: Float = 0f) {
    c.save(); c.rotate(rot)
    p.style = Paint.Style.FILL; p.color = color
    c.drawOval(RectF(cx - rx, cy - ry, cx + rx, cy + ry), p)
    c.restore()
}
