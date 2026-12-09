package com.example.cat_cam.data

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
import kotlin.random.Random

/**
 * 실제 카메라가 붙기 전까지 위젯/알림을 확인하기 위한 가짜 CCTV 스냅샷.
 * 처음 만든 '냥캠 잠금화면 위젯' 목업의 장면(보라빛 거실, 치즈, 낚싯대·털실 장난감,
 * 노란 감지 박스, CAM 01 OSD)을 320x160 좌표계 그대로 그린다.
 */
object FakeSnapshot {
    private const val FUR = 0xFFF4A259.toInt()
    private const val FUR_DARK = 0xFFD9803A.toInt()
    private const val CREAM = 0xFFFFF3E4.toInt()
    private const val PINK = 0xFFFF9FB2.toInt()
    private const val INK = 0xFF2A2233.toInt()
    private const val TOY = 0xFF7CC6FE.toInt()
    private const val TOY2 = 0xFFFFD166.toInt()

    fun create(scale: Float = 2f, confidence: Int = 98): Bitmap {
        val w = 320f
        val h = 160f
        val bmp = Bitmap.createBitmap((w * scale).toInt(), (h * scale).toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(scale, scale)
        val p = Paint(Paint.ANTI_ALIAS_FLAG)

        // 방 배경 (위 #5a4466 → 아래 #3b2f4a)
        p.shader = LinearGradient(0f, 0f, 0f, h, 0xFF5A4466.toInt(), 0xFF3B2F4A.toInt(), Shader.TileMode.CLAMP)
        c.drawRect(0f, 0f, w, h, p)
        p.shader = null

        fill(c, p, "M230,0 L300,0 L260,110 L190,110 Z", Color.argb(15, 255, 255, 255)) // 창문 빛
        p.color = INK; c.drawRect(0f, 138f, w, h, p)                                    // 바닥
        p.color = Color.argb(64, 0, 0, 0); c.drawOval(RectF(95f, 140f, 235f, 152f), p) // 그림자

        // 고양이 포즈를 조금씩 바꿔서 스냅샷이 갱신되는 게 보이게
        val swing = -10f + Random.nextFloat() * 26f
        val ballX = 262f + Random.nextFloat() * 34f
        val pawUp = Random.nextBoolean()

        // 낚싯대 장난감
        c.save(); c.rotate(swing, 70f, -6f)
        p.color = Color.argb(204, 255, 250, 243); p.strokeWidth = 1.2f
        c.drawLine(70f, -6f, 70f, 52f, p)
        c.save(); c.translate(70f, 56f)
        oval(c, p, -5f, 6f, 4f, 11f, 0xFFFF8FAB.toInt(), 20f)
        oval(c, p, 5f, 6f, 4f, 11f, TOY, -20f)
        oval(c, p, 0f, 8f, 3.5f, 12f, TOY2)
        p.color = TOY2; c.drawCircle(0f, -1f, 4f, p)
        c.restore(); c.restore()

        // 털실 공
        c.save(); c.translate(ballX, 146f); c.rotate((ballX - 262f) * 7f)
        p.color = TOY; c.drawCircle(0f, -9f, 9f, p)
        stroke(c, p, "M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1", 0xFF3D8FC9.toInt(), 1.3f)
        c.restore()

        // 꼬리 · 몸통
        fill(c, p, "M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z", FUR)
        p.color = FUR; c.drawOval(RectF(128f, 94f, 216f, 146f), p)
        stroke(c, p, "M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0", FUR_DARK, 3f)
        p.color = FUR; c.drawOval(RectF(182f, 134f, 210f, 146f), p)
        p.color = CREAM; c.drawOval(RectF(137f, 134f, 159f, 146f), p)

        // 앞발 (가끔 장난감 향해 휘두르기)
        c.save(); if (pawUp) c.rotate(-55f, 128f, 112f)
        p.color = FUR; c.drawRoundRect(RectF(120f, 108f, 135f, 142f), 7.5f, 7.5f, p)
        p.color = CREAM; c.drawOval(RectF(118.5f, 134f, 136.5f, 146f), p)
        c.restore()

        // 머리
        c.save(); if (pawUp) c.rotate(-7f, 122f, 100f)
        fill(c, p, "M100,78 L104,52 L120,70 Z", FUR); fill(c, p, "M104,72 L106,59 L114,68 Z", PINK)
        fill(c, p, "M134,70 L148,52 L148,78 Z", FUR); fill(c, p, "M138,68 L146,59 L145,72 Z", PINK)
        p.color = FUR; c.drawOval(RectF(94f, 65f, 154f, 115f), p)
        stroke(c, p, "M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10", FUR_DARK, 3f)
        p.color = CREAM; c.drawOval(RectF(111f, 92f, 137f, 110f), p)
        p.color = INK; c.drawOval(RectF(106f, 81f, 118f, 95f), p); c.drawOval(RectF(130f, 81f, 142f, 95f), p)
        p.color = Color.WHITE; c.drawCircle(110f, 85f, 2.2f, p); c.drawCircle(134f, 85f, 2.2f, p)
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
        p.color = INK; c.drawText(label, box.left + 4.25f, box.top - 3.5f, p)
        p.isFakeBoldText = false

        // OSD
        p.color = Color.argb(191, 255, 255, 255); p.textSize = 9f
        c.drawText("CAM 01 · 거실", 8f, 15f, p)
        val ts = SimpleDateFormat("yyyy.MM.dd HH:mm:ss", Locale.KOREA).format(Date())
        c.drawText(ts, w - 8f - p.measureText(ts), 15f, p)
        return bmp
    }

    private fun fill(c: Canvas, p: Paint, d: String, color: Int) {
        p.style = Paint.Style.FILL; p.color = color
        c.drawPath(PathParser.createPathFromPathData(d), p)
    }

    private fun stroke(c: Canvas, p: Paint, d: String, color: Int, width: Float) {
        p.style = Paint.Style.STROKE; p.color = color; p.strokeWidth = width; p.strokeCap = Paint.Cap.ROUND
        c.drawPath(PathParser.createPathFromPathData(d), p)
        p.style = Paint.Style.FILL
    }

    private fun oval(c: Canvas, p: Paint, cx: Float, cy: Float, rx: Float, ry: Float, color: Int, rot: Float = 0f) {
        c.save(); c.rotate(rot)
        p.style = Paint.Style.FILL; p.color = color
        c.drawOval(RectF(cx - rx, cy - ry, cx + rx, cy + ry), p)
        c.restore()
    }
}
