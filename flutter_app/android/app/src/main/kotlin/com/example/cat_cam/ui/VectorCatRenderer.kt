package com.example.cat_cam.ui

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import androidx.core.graphics.PathParser
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

enum class BreedEarStyle { NORMAL, FOLDED, LARGE, TUFTED, ROUND }
enum class BreedBodyStyle { NORMAL, FLUFFY, CHUBBY, SLEEK }
enum class BreedCoatPattern { TABBY, CLASSIC_SWIRL, TUXEDO, CALICO, COW, TORTIE, POINT_MASK, SOLID, ROSETTE, SPHYNX }

data class CatBreedSpec(
    val id: String,
    val name: String,
    val fur: Int,
    val furSecondary: Int,
    val muzzle: Int,
    val earInner: Int,
    val nose: Int,
    val cheek: Int,
    val eyeLeft: Int,
    val eyeRight: Int,
    val earStyle: BreedEarStyle = BreedEarStyle.NORMAL,
    val bodyStyle: BreedBodyStyle = BreedBodyStyle.NORMAL,
    val pattern: BreedCoatPattern = BreedCoatPattern.SOLID,
    val whitePaws: Boolean = true,
    val hasRuff: Boolean = false,
    val hasVBlaze: Boolean = false,
    val hasBib: Boolean = false,
    val altRightEarColor: Int? = null,
)

/**
 * 20종 품종 × 8가지 활동(`PLAY / SLEEP / WALK / HOSPITAL / HOME / BATH / EAT / GROOM`)
 * 순수 벡터 Canvas/Path 렌더러 (Flutter/Windows와 동일 사양).
 */
object VectorCatRenderer {
    private const val INK = 0xFF151B24.toInt()
    private const val TOY = 0xFF59A5FF.toInt()
    private const val TOY2 = 0xFF3182F6.toInt()

    private fun rgb(r: Int, g: Int, b: Int): Int = Color.rgb(r, g, b)

    val all: List<CatBreedSpec> = listOf(
        // 1. 태비 · 줄무늬
        CatBreedSpec("cheese_tabby", "치즈 태비", rgb(255, 169, 64), rgb(223, 126, 27), rgb(255, 245, 230), rgb(255, 149, 168), rgb(255, 122, 144), rgb(255, 159, 178), INK, INK, pattern = BreedCoatPattern.TABBY),
        CatBreedSpec("mackerel_tabby", "고등어 태비", rgb(154, 164, 178), rgb(71, 81, 97), rgb(246, 248, 250), rgb(255, 158, 176), rgb(217, 114, 130), rgb(255, 168, 184), rgb(107, 203, 119), rgb(107, 203, 119), pattern = BreedCoatPattern.TABBY),
        CatBreedSpec("cream_tabby", "크림 태비", rgb(247, 213, 156), rgb(217, 158, 91), rgb(255, 251, 242), rgb(255, 178, 191), rgb(255, 141, 160), rgb(255, 184, 198), rgb(217, 138, 43), rgb(217, 138, 43), pattern = BreedCoatPattern.TABBY),
        CatBreedSpec("american_shorthair", "아메리칸 쇼트헤어", rgb(197, 204, 214), rgb(62, 70, 82), rgb(244, 246, 249), rgb(255, 163, 181), rgb(196, 92, 110), rgb(255, 168, 184), rgb(60, 179, 113), rgb(60, 179, 113), bodyStyle = BreedBodyStyle.CHUBBY, pattern = BreedCoatPattern.CLASSIC_SWIRL, whitePaws = false),
        // 2. 얼룩 · 바이컬러
        CatBreedSpec("calico", "삼색이", rgb(253, 251, 247), rgb(255, 148, 54), rgb(45, 51, 61), rgb(255, 157, 176), rgb(255, 122, 144), rgb(255, 166, 184), INK, INK, pattern = BreedCoatPattern.CALICO, altRightEarColor = rgb(45, 51, 61)),
        CatBreedSpec("tuxedo", "턱시도", rgb(39, 45, 56), rgb(20, 24, 32), Color.WHITE, rgb(84, 94, 110), rgb(66, 74, 88), rgb(255, 138, 160), rgb(255, 201, 71), rgb(255, 201, 71), pattern = BreedCoatPattern.TUXEDO, hasBib = true),
        CatBreedSpec("cow", "젖소 냥이", rgb(250, 250, 250), rgb(37, 42, 51), Color.WHITE, rgb(255, 163, 181), rgb(37, 42, 51), rgb(255, 168, 184), INK, INK, pattern = BreedCoatPattern.COW, altRightEarColor = rgb(37, 42, 51)),
        CatBreedSpec("tortoiseshell", "카오스", rgb(62, 48, 40), rgb(227, 139, 41), rgb(243, 198, 119), rgb(140, 107, 93), rgb(46, 34, 29), rgb(230, 138, 110), rgb(245, 166, 35), rgb(245, 166, 35), pattern = BreedCoatPattern.TORTIE, whitePaws = false),
        // 3. 포인트 · 샴계
        CatBreedSpec("siamese", "샴", rgb(243, 230, 211), rgb(74, 52, 40), rgb(74, 52, 40), rgb(59, 40, 30), rgb(44, 29, 22), rgb(201, 157, 136), rgb(76, 168, 255), rgb(76, 168, 255), earStyle = BreedEarStyle.LARGE, bodyStyle = BreedBodyStyle.SLEEK, pattern = BreedCoatPattern.POINT_MASK, whitePaws = false),
        CatBreedSpec("ragdoll", "랙돌", rgb(247, 245, 242), rgb(107, 83, 68), Color.WHITE, rgb(140, 115, 100), rgb(255, 141, 160), rgb(255, 178, 194), rgb(79, 168, 255), rgb(79, 168, 255), bodyStyle = BreedBodyStyle.FLUFFY, pattern = BreedCoatPattern.POINT_MASK, hasRuff = true, hasVBlaze = true),
        CatBreedSpec("birman", "버만", rgb(245, 234, 216), rgb(93, 68, 54), Color.WHITE, rgb(112, 85, 71), rgb(62, 43, 34), rgb(221, 168, 152), rgb(59, 130, 246), rgb(59, 130, 246), bodyStyle = BreedBodyStyle.FLUFFY, pattern = BreedCoatPattern.POINT_MASK, whitePaws = true, hasRuff = true),
        CatBreedSpec("himalayan", "히말라얀", rgb(253, 248, 238), rgb(58, 40, 32), rgb(58, 40, 32), rgb(43, 28, 22), rgb(36, 23, 18), rgb(179, 134, 120), rgb(89, 180, 255), rgb(89, 180, 255), earStyle = BreedEarStyle.ROUND, bodyStyle = BreedBodyStyle.FLUFFY, pattern = BreedCoatPattern.POINT_MASK, whitePaws = false, hasRuff = true),
        // 4. 단색 · 클래식
        CatBreedSpec("russian_blue", "러시안 블루", rgb(109, 123, 141), rgb(82, 95, 112), rgb(139, 153, 171), rgb(158, 135, 153), rgb(71, 83, 99), rgb(158, 170, 192), rgb(46, 204, 113), rgb(46, 204, 113), bodyStyle = BreedBodyStyle.SLEEK, pattern = BreedCoatPattern.SOLID, whitePaws = false),
        CatBreedSpec("bombay", "봄베이 블랙", rgb(31, 36, 45), rgb(18, 21, 27), rgb(43, 49, 61), rgb(59, 66, 82), rgb(17, 19, 24), rgb(71, 78, 94), rgb(255, 176, 32), rgb(255, 176, 32), pattern = BreedCoatPattern.SOLID, whitePaws = false),
        CatBreedSpec("turkish_angora", "터키시 앙고라", rgb(252, 252, 253), rgb(229, 234, 240), Color.WHITE, rgb(255, 168, 186), rgb(255, 136, 158), rgb(255, 182, 196), rgb(59, 158, 255), rgb(255, 193, 51), bodyStyle = BreedBodyStyle.FLUFFY, pattern = BreedCoatPattern.SOLID, hasRuff = true),
        CatBreedSpec("british_shorthair", "브리티시 쇼트헤어", rgb(125, 137, 151), rgb(93, 104, 117), rgb(154, 165, 178), rgb(142, 130, 142), rgb(80, 89, 102), rgb(171, 160, 174), rgb(230, 126, 34), rgb(230, 126, 34), earStyle = BreedEarStyle.ROUND, bodyStyle = BreedBodyStyle.CHUBBY, pattern = BreedCoatPattern.SOLID, whitePaws = false),
        // 5. 개성파 · 특수모
        CatBreedSpec("scottish_fold", "스코티시 폴드", rgb(230, 223, 213), rgb(181, 170, 155), rgb(255, 252, 247), rgb(255, 163, 181), rgb(255, 136, 158), rgb(255, 181, 194), rgb(217, 130, 43), rgb(217, 130, 43), earStyle = BreedEarStyle.FOLDED, bodyStyle = BreedBodyStyle.CHUBBY, pattern = BreedCoatPattern.TABBY),
        CatBreedSpec("persian", "페르시안 친칠라", rgb(243, 246, 250), rgb(188, 197, 209), Color.WHITE, rgb(255, 175, 192), rgb(229, 115, 136), rgb(255, 181, 196), rgb(40, 180, 133), rgb(40, 180, 133), earStyle = BreedEarStyle.ROUND, bodyStyle = BreedBodyStyle.FLUFFY, pattern = BreedCoatPattern.SOLID, hasRuff = true),
        CatBreedSpec("bengal", "뱅갈", rgb(240, 162, 59), rgb(92, 51, 20), rgb(255, 240, 217), rgb(230, 145, 122), rgb(196, 92, 70), rgb(232, 154, 132), rgb(57, 181, 107), rgb(57, 181, 107), pattern = BreedCoatPattern.ROSETTE, whitePaws = false),
        CatBreedSpec("sphynx", "스핑크스", rgb(242, 207, 194), rgb(201, 150, 132), rgb(251, 231, 223), rgb(232, 152, 152), rgb(223, 130, 136), rgb(240, 150, 158), rgb(76, 168, 255), rgb(76, 168, 255), earStyle = BreedEarStyle.LARGE, bodyStyle = BreedBodyStyle.SLEEK, pattern = BreedCoatPattern.SPHYNX, whitePaws = false),
    )

    fun byId(id: String?): CatBreedSpec = all.firstOrNull { it.id == id } ?: all.first()

    fun drawActor(
        c: Canvas,
        p: Paint,
        elapsedMs: Long,
        mode: CatSceneRenderer.Mode,
        breedId: String?,
        overlayOnly: Boolean,
    ) {
        val b = byId(breedId)
        when (mode) {
            CatSceneRenderer.Mode.PLAY -> drawPlay(c, p, elapsedMs, b, overlayOnly)
            CatSceneRenderer.Mode.SLEEP -> drawSleep(c, p, elapsedMs, b)
            CatSceneRenderer.Mode.WALK -> drawWalk(c, p, elapsedMs, b, overlayOnly)
            CatSceneRenderer.Mode.HOSPITAL -> drawHospital(c, p, elapsedMs, b, overlayOnly)
            CatSceneRenderer.Mode.HOME -> drawHome(c, p, elapsedMs, b, overlayOnly)
            CatSceneRenderer.Mode.BATH -> drawBath(c, p, elapsedMs, b, overlayOnly)
            CatSceneRenderer.Mode.EAT -> drawEat(c, p, elapsedMs, b, overlayOnly)
            CatSceneRenderer.Mode.GROOM -> drawGroom(c, p, elapsedMs, b, overlayOnly)
        }
    }

    private fun isBright(col: Int): Boolean {
        val lum = 0.299 * Color.red(col) + 0.587 * Color.green(col) + 0.114 * Color.blue(col)
        return lum > 220.0
    }

    private fun isDark(col: Int): Boolean {
        val lum = 0.299 * Color.red(col) + 0.587 * Color.green(col) + 0.114 * Color.blue(col)
        return lum < 55.0
    }

    private fun pawColor(b: CatBreedSpec): Int = when {
        b.pattern == BreedCoatPattern.POINT_MASK && !b.whitePaws -> b.furSecondary
        b.whitePaws -> if (b.pattern == BreedCoatPattern.CALICO) Color.WHITE else b.muzzle
        else -> b.fur
    }

    private fun tailColor(b: CatBreedSpec): Int = when (b.pattern) {
        BreedCoatPattern.POINT_MASK, BreedCoatPattern.CALICO, BreedCoatPattern.COW -> b.furSecondary
        else -> b.fur
    }

    private fun ovalBrightOutline(c: Canvas, p: Paint, r: RectF, col: Int) {
        p.style = Paint.Style.FILL
        p.color = col
        c.drawOval(r, p)
        if (isBright(col)) {
            p.style = Paint.Style.STROKE
            p.strokeWidth = 1.2f
            p.color = 0xFFD0D7E2.toInt()
            c.drawOval(r, p)
            p.style = Paint.Style.FILL
        }
    }

    private fun drawTorsoMarkings(c: Canvas, p: Paint, b: CatBreedSpec, compact: Boolean) {
        p.style = Paint.Style.FILL
        when (b.pattern) {
            BreedCoatPattern.TABBY -> stroke(c, p, "M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0", b.furSecondary, 3f)
            BreedCoatPattern.CLASSIC_SWIRL -> {
                stroke(c, p, "M148,103 q10,-8 20,0 M170,99 q10,-8 20,0", b.furSecondary, 3.6f)
                p.style = Paint.Style.STROKE
                p.strokeWidth = 3.2f
                p.color = b.furSecondary
                c.drawOval(RectF(158f, 108f, 192f, 134f), p)
                p.style = Paint.Style.FILL
                c.drawCircle(175f, 121f, 5f, p)
            }
            BreedCoatPattern.TUXEDO -> if (b.hasBib) {
                p.color = b.muzzle
                c.drawOval(RectF(128f, 104f, 154f, 136f), p)
            }
            BreedCoatPattern.CALICO -> {
                p.color = b.furSecondary
                c.drawOval(RectF(156f, 95f, 194f, 124f), p)
                c.drawOval(RectF(142f, 112f, 166f, 130f), p)
                p.color = b.muzzle
                c.drawOval(RectF(176f, 110f, 212f, 138f), p)
            }
            BreedCoatPattern.COW -> {
                p.color = b.furSecondary
                c.drawOval(RectF(152f, 98f, 182f, 126f), p)
                c.drawOval(RectF(184f, 108f, 210f, 132f), p)
                c.drawCircle(146f, 125f, 7f, p)
            }
            BreedCoatPattern.TORTIE -> {
                p.color = b.furSecondary
                c.drawOval(RectF(150f, 102f, 166f, 115f), p)
                c.drawOval(RectF(175f, 98f, 194f, 114f), p)
                c.drawOval(RectF(162f, 120f, 180f, 134f), p)
                c.drawOval(RectF(190f, 118f, 206f, 131f), p)
                p.color = b.muzzle
                c.drawCircle(170f, 110f, 4.5f, p)
            }
            BreedCoatPattern.ROSETTE -> {
                for ((ox, oy) in listOf(154f to 112f, 174f to 106f, 192f to 116f, 164f to 126f, 183f to 128f)) {
                    p.color = b.furSecondary
                    c.drawCircle(ox, oy, 6.2f, p)
                    p.color = 0xFFD68227.toInt()
                    c.drawCircle(ox, oy, 3.2f, p)
                }
            }
            BreedCoatPattern.SPHYNX -> {
                val wCol = Color.argb(140, Color.red(b.furSecondary), Color.green(b.furSecondary), Color.blue(b.furSecondary))
                stroke(c, p, "M146,102 q10,4 20,0 M152,110 q12,4 24,0 M182,102 q8,4 16,0", wCol, 1.6f)
            }
            BreedCoatPattern.POINT_MASK, BreedCoatPattern.SOLID -> {
                if (b.id == "persian") {
                    stroke(c, p, "M152,102 q10,-4 20,0 M174,100 q10,-4 20,0", b.furSecondary, 2.2f)
                }
                if (b.hasRuff) {
                    p.color = if (b.pattern == BreedCoatPattern.POINT_MASK && b.muzzle == b.furSecondary) 0xFFFFF8EE.toInt() else b.muzzle
                    c.drawOval(if (compact) RectF(126f, 104f, 156f, 136f) else RectF(124f, 102f, 158f, 138f), p)
                }
            }
        }
    }

    private fun drawTail(c: Canvas, p: Paint, b: CatBreedSpec, normalD: String, strokeD: String, strokeW: Float) {
        val tc = tailColor(b)
        when (b.bodyStyle) {
            BreedBodyStyle.FLUFFY -> stroke(c, p, strokeD, tc, strokeW)
            BreedBodyStyle.SLEEK -> stroke(c, p, strokeD, tc, strokeW * 0.48f)
            else -> fill(c, p, normalD, tc)
        }
    }

    private fun drawPlay(c: Canvas, p: Paint, elapsedMs: Long, b: CatBreedSpec, overlayOnly: Boolean) {
        val tail = pingPong(elapsedMs, 1600, -8f, 14f)
        val wand = pingPong(elapsedMs, 2400, -9f, 13f)
        val pupilX = pingPong(elapsedMs, 2400, -1.8f, 1.2f)
        val pupilY = pingPong(elapsedMs, 2400, -1f, -2f)
        val ballX = pingPong(elapsedMs, 2400, 72f, 98f)
        val ballSpin = pingPong(elapsedMs, 2400, -210f, 0f)
        val paw = keyframes(elapsedMs, 2400, intArrayOf(0, 720, 1080, 1320, 1560, 1920, 2400), floatArrayOf(0f, 0f, -62f, -48f, -70f, 0f, 0f))
        val head = keyframes(elapsedMs, 2400, intArrayOf(0, 1080, 1560, 2400), floatArrayOf(0f, -7f, -7f, 0f))
        val wiggle = keyframes(elapsedMs, 2400, intArrayOf(0, 720, 960, 1680, 2400), floatArrayOf(0f, 0f, -3f, -3f, 0f))

        p.style = Paint.Style.FILL
        p.color = if (overlayOnly) Color.argb(42, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(108f, 140f, 228f, 151f), p)
        c.drawOval(RectF(ballX - 9f, 143f, ballX + 9f, 149f), p)

        c.save()
        if (overlayOnly) {
            c.rotate(wand, 62f, 30f)
            stroke(c, p, "M56,28 L68,38", 0xFF8B95A1.toInt(), 3.2f)
            p.color = TOY2
            c.drawCircle(56f, 28f, 2.8f, p)
            p.color = Color.argb(210, 180, 190, 205)
            p.strokeWidth = 1.3f
            c.drawLine(68f, 38f, 72f, 58f, p)
            c.translate(72f, 62f)
        } else {
            c.rotate(wand, 70f, -6f)
            p.color = Color.argb(204, 255, 250, 243)
            p.strokeWidth = 1.2f
            c.drawLine(70f, -6f, 70f, 52f, p)
            c.translate(70f, 56f)
        }
        oval(c, p, -5f, 6f, 4f, 10.5f, 0xFFFF7E95.toInt(), 20f)
        oval(c, p, 5f, 6f, 4f, 10.5f, TOY, -20f)
        oval(c, p, 0f, 7.5f, 3.5f, 11.5f, 0xFFFFC247.toInt())
        p.color = 0xFFFFC247.toInt()
        c.drawCircle(0f, -1f, 3.8f, p)
        c.restore()

        c.save()
        c.rotate(tail, 208f, 128f)
        drawTail(c, p, b, "M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z", "M205,123 C232,118 240,94 230,78", 14f)
        c.restore()

        c.save()
        c.translate(0f, wiggle)
        val tRect = when (b.bodyStyle) {
            BreedBodyStyle.CHUBBY -> RectF(124f, 90f, 220f, 147f)
            BreedBodyStyle.SLEEK -> RectF(132f, 97f, 212f, 145f)
            BreedBodyStyle.FLUFFY -> RectF(124f, 92f, 219f, 147f)
            BreedBodyStyle.NORMAL -> RectF(128f, 94f, 216f, 146f)
        }
        ovalBrightOutline(c, p, tRect, b.fur)
        drawTorsoMarkings(c, p, b, false)
        p.color = pawColor(b)
        c.drawOval(RectF(182f, 134f, 210f, 146f), p)
        c.drawOval(RectF(137f, 134f, 159f, 146f), p)
        c.restore()

        c.save()
        c.rotate(paw, 128f, 112f)
        p.color = if (b.pattern == BreedCoatPattern.POINT_MASK) b.furSecondary else b.fur
        c.drawRoundRect(RectF(120f, 108f, 135f, 142f), 7.5f, 7.5f, p)
        p.color = pawColor(b)
        c.drawOval(RectF(118.5f, 134f, 136.5f, 146f), p)
        c.restore()

        val wc = if (overlayOnly) Color.argb(220, 120, 130, 145) else Color.argb(204, 255, 250, 243)
        drawHead(c, p, b, 122f, 100f, head, pupilX, pupilY, false, wc, false)

        c.save()
        c.translate(ballX, 145f)
        c.rotate(ballSpin)
        p.color = TOY
        c.drawCircle(0f, -9f, 9f, p)
        stroke(c, p, "M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1", 0xFF2563EB.toInt(), 1.4f)
        c.restore()
    }

    private fun drawSleep(c: Canvas, p: Paint, elapsedMs: Long, b: CatBreedSpec) {
        val breath = pingPong(elapsedMs, 3200, 0f, 1f)
        val tail = pingPong(elapsedMs, 3800, -24f, -15f)
        val zFloat = (elapsedMs % 2800) / 2800f

        p.style = Paint.Style.FILL
        p.color = Color.argb(45, 20, 26, 36)
        c.drawOval(RectF(80f, 137f, 244f, 152f), p)
        p.color = 0xFFCFD9E6.toInt()
        c.drawOval(RectF(84f, 128f, 240f, 150f), p)
        p.color = 0xFFEBF1F8.toInt()
        c.drawOval(RectF(91f, 126f, 233f, 145f), p)

        c.save()
        c.rotate(tail, 206f, 132f)
        drawTail(c, p, b, "M204,132 C232,130 240,108 228,94 C224,89 218,93 221,98 C227,108 221,121 202,124 Z", "M203,128 C230,126 238,108 228,94", 13f)
        c.restore()

        ovalBrightOutline(c, p, RectF(124f, 98f - breath * 2.8f, 218f, 143f), b.fur)
        drawTorsoMarkings(c, p, b, true)
        p.color = pawColor(b)
        c.drawOval(RectF(108f, 131f, 130f, 142f), p)
        c.drawOval(RectF(132f, 132f, 152f, 142f), p)

        c.save()
        c.translate(4f, 10f - breath)
        drawHead(c, p, b, 122f, 100f, -7f, 0f, 0f, true, Color.argb(200, 140, 150, 165), false)
        val bubR = 2.4f + breath * 3.6f
        val bx = 104f - breath * 2f
        val by = 99f - breath * 1.5f
        p.color = Color.argb(135, 210, 234, 255)
        c.drawCircle(bx, by, bubR, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1.1f
        p.color = Color.argb(210, 255, 255, 255)
        c.drawCircle(bx, by, bubR, p)
        p.style = Paint.Style.FILL
        p.color = Color.WHITE
        c.drawCircle(bx - bubR * 0.32f, by - bubR * 0.32f, 1.1f, p)
        c.restore()

        val z1Y = 58f - zFloat * 14f
        val z1A = ((1f - abs(zFloat * 2f - 1f)) * 230).toInt().coerceIn(40, 230)
        stroke(c, p, "M158,$z1Y h9 l-9,9 h9", Color.argb(z1A, 107, 124, 255), 2.3f)
        val z2P = ((elapsedMs + 1400) % 2800) / 2800f
        val z2Y = 46f - z2P * 12f
        val z2A = ((1f - abs(z2P * 2f - 1f)) * 210).toInt().coerceIn(30, 210)
        stroke(c, p, "M174,$z2Y h6.5 l-6.5,6.5 h6.5", Color.argb(z2A, 120, 165, 255), 1.9f)
    }

    private fun drawWalk(c: Canvas, p: Paint, elapsedMs: Long, b: CatBreedSpec, overlayOnly: Boolean) {
        val phase = ((elapsedMs % 860) / 860.0) * 2 * PI
        val swing = (sin(phase) * 21.0).toFloat()
        val bob = (-abs(sin(phase)) * 4.0).toFloat()
        val tail = pingPong(elapsedMs, 860, 6f, 18f)

        p.style = Paint.Style.FILL
        p.color = if (overlayOnly) Color.argb(40, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(110f, 142f, 222f, 150f), p)

        fun leaf(cx: Float, cy: Float, rx: Float, ry: Float, col: Int, deg: Float) {
            c.save(); c.translate(cx, cy); c.rotate(deg); p.color = col
            c.drawOval(RectF(-rx, -ry, rx, ry), p); c.restore()
        }
        leaf(92f + ((elapsedMs / 18) % 145), 145f, 4.5f, 2.2f, 0xFF2EB875.toInt(), -15f)
        leaf(92f + (((elapsedMs + 1300) / 18) % 145), 147f, 3.8f, 1.9f, 0xFF5CD699.toInt(), 12f)

        drawWalkLeg(c, p, b, 140f, 122f + bob, swing, true)
        drawWalkLeg(c, p, b, 186f, 122f + bob, -swing, true)

        c.save()
        c.translate(0f, bob)
        c.rotate(tail, 204f, 112f)
        drawTail(c, p, b, "M202,114 C224,104 236,74 226,55 C222,49 215,53 218,60 C224,74 216,96 200,104 Z", "M202,110 C224,102 234,74 224,56", 13f)
        c.restore()

        c.save()
        c.translate(0f, bob)
        ovalBrightOutline(c, p, RectF(126f, 92f, 212f, 136f), b.fur)
        drawTorsoMarkings(c, p, b, true)
        stroke(c, p, "M134,98 C132,114 136,126 146,132 M148,94 C150,112 148,124 144,132", 0xFF2EB875.toInt(), 3.6f)
        p.color = 0xFFFFC233.toInt()
        c.drawCircle(131f, 118f, 3.6f, p)
        p.color = 0xFFB87400.toInt()
        c.drawCircle(131f, 118.5f, 1.1f, p)
        c.restore()

        drawWalkLeg(c, p, b, 128f, 122f + bob, -swing, false)
        drawWalkLeg(c, p, b, 196f, 122f + bob, swing, false)

        c.save()
        c.translate(0f, bob * 0.85f)
        val wc = if (overlayOnly) Color.argb(220, 120, 130, 145) else Color.argb(204, 255, 250, 243)
        drawHead(c, p, b, 122f, 98f, 3f, -1.6f, -1.2f, false, wc, false)
        c.restore()

        val bx = 68f + sin(elapsedMs / 360.0).toFloat() * 5f
        val by = 62f + cos(elapsedMs / 280.0).toFloat() * 6f
        val flap = 0.42f + pingPong(elapsedMs, 240, 0f, 0.58f)
        c.save()
        c.translate(bx, by)
        c.scale(flap, 1f)
        p.color = 0xFFFFC83D.toInt()
        c.drawOval(RectF(-8f, -7f, 0f, 2f), p)
        c.drawOval(RectF(0f, -7f, 8f, 2f), p)
        p.color = 0xFFFF7E95.toInt()
        c.drawOval(RectF(-6f, 0f, 0f, 6.5f), p)
        c.drawOval(RectF(0f, 0f, 6f, 6.5f), p)
        c.restore()
    }

    private fun drawWalkLeg(c: Canvas, p: Paint, b: CatBreedSpec, x: Float, y: Float, angle: Float, dark: Boolean) {
        val legCol = if (dark) {
            Color.rgb((Color.red(b.fur) * 0.84f).toInt(), (Color.green(b.fur) * 0.84f).toInt(), (Color.blue(b.fur) * 0.84f).toInt())
        } else if (b.pattern == BreedCoatPattern.POINT_MASK) b.furSecondary else b.fur
        c.save()
        c.rotate(angle, x + 5.5f, y)
        p.style = Paint.Style.FILL
        p.color = legCol
        c.drawRoundRect(RectF(x, y, x + 11f, y + 23f), 5.5f, 5.5f, p)
        p.color = pawColor(b)
        c.drawOval(RectF(x - 1f, y + 18f, x + 12f, y + 25f), p)
        c.restore()
    }

    private fun drawHospital(c: Canvas, p: Paint, elapsedMs: Long, b: CatBreedSpec, overlayOnly: Boolean) {
        val tail = pingPong(elapsedMs, 2600, -12f, 2f)
        val head = pingPong(elapsedMs, 3000, -2.5f, 3.5f)
        val pupilX = pingPong(elapsedMs, 3000, -1.8f, 1.5f)
        val bc = elapsedMs % 2800
        val blink = bc in 2620..2780
        val hp = pingPong(elapsedMs, 1200, 0.9f, 1.14f)
        val hb = pingPong(elapsedMs, 1800, -3f, 3f)

        p.style = Paint.Style.FILL
        p.color = if (overlayOnly) Color.argb(42, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(118f, 141f, 218f, 150f), p)
        c.drawOval(RectF(58f, 142f, 92f, 149f), p)

        p.color = 0xFFD0D8E4.toInt(); c.drawRoundRect(RectF(69f, 112f, 81f, 120f), 3f, 3f, p)
        p.color = 0xFFF2F5FA.toInt(); c.drawRoundRect(RectF(59f, 117f, 91f, 144f), 6f, 6f, p)
        p.color = 0xFFDCE3EE.toInt(); c.drawRoundRect(RectF(59f, 136f, 91f, 144f), 5f, 5f, p)
        p.color = 0xFFF04452.toInt()
        c.drawRoundRect(RectF(73f, 123.5f, 77f, 136.5f), 1.5f, 1.5f, p)
        c.drawRoundRect(RectF(68.5f, 128f, 81.5f, 132f), 1.5f, 1.5f, p)

        c.save(); c.rotate(tail, 198f, 134f)
        fill(c, p, "M196,134 C222,132 228,112 218,98 C214,93 208,97 211,102 C217,112 211,124 194,126 Z", tailColor(b))
        c.restore()

        ovalBrightOutline(c, p, RectF(126f, 98f, 202f, 146f), b.fur)
        p.color = b.muzzle; c.drawOval(RectF(140f, 108f, 174f, 142f), p)
        p.color = pawColor(b)
        c.drawOval(RectF(124f, 135f, 143f, 146f), p)
        c.drawOval(RectF(146f, 135f, 165f, 146f), p)

        c.save(); c.rotate(head, 126f, 98f)
        p.color = Color.argb(115, 196, 224, 255); c.drawOval(RectF(82f, 54f, 170f, 122f), p)
        p.style = Paint.Style.STROKE; p.strokeWidth = 1.8f; p.color = Color.argb(190, 106, 174, 255)
        c.drawOval(RectF(82f, 54f, 170f, 122f), p)
        p.style = Paint.Style.FILL; c.restore()

        drawHead(c, p, b, 126f, 98f, head, pupilX, -0.8f, blink, Color.argb(200, 135, 148, 165), true)

        c.save(); c.rotate(head, 126f, 98f)
        fill(c, p, "M90,98 C100,122 150,122 160,98 L149,104 C139,116 111,116 101,104 Z", Color.argb(165, 225, 240, 255))
        stroke(c, p, "M90,98 C100,122 150,122 160,98", Color.argb(210, 96, 168, 255), 1.6f)
        c.restore()

        c.save(); c.translate(172f, 52f + hb); c.scale(hp, hp)
        fill(c, p, "M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z", 0xFFF04452.toInt())
        c.restore()
    }

    private fun drawHome(c: Canvas, p: Paint, elapsedMs: Long, b: CatBreedSpec, overlayOnly: Boolean) {
        val tail = pingPong(elapsedMs, 2800, -7f, 8f)
        val pom = pingPong(elapsedMs, 2200, -10f, 10f)
        val bc = elapsedMs % 3200
        val blink = bc in 2950..3140
        val pupilX = pingPong(elapsedMs, 3400, -1.5f, 1.5f)

        p.style = Paint.Style.FILL
        p.color = if (overlayOnly) Color.argb(40, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(90f, 142f, 236f, 152f), p)

        p.color = 0xFFD6A87C.toInt(); c.drawRoundRect(RectF(94f, 134f, 234f, 148f), 6f, 6f, p)
        p.color = 0xFFF2E6D5.toInt(); c.drawRoundRect(RectF(94f, 134f, 234f, 139f), 4f, 4f, p)
        p.color = 0xFFC49263.toInt()
        c.drawRoundRect(RectF(116f, 108f, 129f, 136f), 3f, 3f, p)
        c.drawRoundRect(RectF(196f, 108f, 209f, 136f), 3f, 3f, p)
        p.color = 0xFF9E7047.toInt(); p.strokeWidth = 1.6f
        for (sy in listOf(113f, 119f, 125f, 131f)) {
            c.drawLine(117f, sy, 128f, sy, p)
            c.drawLine(197f, sy, 208f, sy, p)
        }
        p.color = 0xFFD6A87C.toInt(); c.drawRoundRect(RectF(98f, 99f, 234f, 111f), 5.5f, 5.5f, p)
        p.color = 0xFFF5EBDC.toInt(); c.drawRoundRect(RectF(98f, 96f, 234f, 103f), 4f, 4f, p)

        c.save(); c.rotate(pom, 224f, 110f)
        p.color = 0xFF9CA3AF.toInt(); p.strokeWidth = 1.4f; c.drawLine(224f, 110f, 224f, 128f, p)
        p.color = TOY; c.drawCircle(224f, 131f, 5.5f, p)
        c.restore()

        c.save(); c.rotate(tail, 206f, 94f)
        fill(c, p, "M204,94 C228,96 234,116 226,128 C223,133 217,129 219,124 C224,114 218,103 202,102 Z", tailColor(b))
        c.restore()

        c.save(); c.translate(0f, -37f)
        ovalBrightOutline(c, p, RectF(126f, 95f, 214f, 139f), b.fur)
        drawTorsoMarkings(c, p, b, true)
        p.color = pawColor(b)
        c.drawOval(RectF(133f, 127f, 152f, 139f), p)
        c.drawOval(RectF(154f, 127f, 173f, 139f), p)
        c.restore()

        c.save(); c.translate(2f, -35f)
        val wc = if (overlayOnly) Color.argb(210, 120, 130, 145) else Color.argb(204, 255, 250, 243)
        drawHead(c, p, b, 122f, 98f, pingPong(elapsedMs, 3400, -2.5f, 2.5f), pupilX, 0f, blink, wc, false)
        c.restore()
    }

    private fun drawBath(c: Canvas, p: Paint, elapsedMs: Long, b: CatBreedSpec, overlayOnly: Boolean) {
        val headBob = pingPong(elapsedMs, 1600, -2f, 2f)
        val headTilt = pingPong(elapsedMs, 1800, -4f, 4f)
        val duckBob = pingPong(elapsedMs, 1400, -1.8f, 1.8f)
        val pupilX = pingPong(elapsedMs, 2200, -1.4f, 1.4f)

        p.style = Paint.Style.FILL
        p.color = if (overlayOnly) Color.argb(40, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(94f, 141f, 232f, 152f), p)

        stroke(c, p, "M62,38 L78,38 L88,48", 0xFF94A3B8.toInt(), 4f)
        c.save(); c.translate(90f, 50f); c.rotate(-32f)
        p.color = 0xFFCBD5E1.toInt(); c.drawRoundRect(RectF(-9f, -4f, 9f, 5f), 4f, 4f, p)
        c.restore()

        for (i in 0 until 4) {
            val cyc = ((elapsedMs + i * 175) % 700) / 700f
            val alpha = ((1f - cyc) * 210).toInt().coerceIn(40, 210)
            p.color = Color.argb(alpha, 96, 185, 255)
            val dx = 94f + i * 7.5f + cyc * 14f
            val dy = 56f + cyc * 44f
            c.drawOval(RectF(dx - 1.5f, dy - 2.75f, dx + 1.5f, dy + 2.75f), p)
        }

        p.color = 0xFF5FA8F5.toInt(); c.drawRoundRect(RectF(104f, 98f, 224f, 126f), 14f, 14f, p)
        ovalBrightOutline(c, p, RectF(126f, 76f, 198f, 122f), b.fur)

        c.save(); c.translate(4f, -12f + headBob)
        val wc = if (overlayOnly) Color.argb(210, 120, 130, 145) else Color.argb(204, 255, 250, 243)
        drawHead(c, p, b, 124f, 96f, headTilt, pupilX, -0.6f, (elapsedMs % 2600) > 2400, wc, false)
        c.save(); c.rotate(headTilt, 124f, 96f)
        for ((fx, fy) in listOf(116f to 62f, 124f to 58f, 132f to 62f)) {
            p.style = Paint.Style.FILL; p.color = Color.WHITE; c.drawCircle(fx, fy, 6.2f, p)
            p.style = Paint.Style.STROKE; p.strokeWidth = 1.2f; p.color = 0xFF93C5FD.toInt(); c.drawCircle(fx, fy, 6.2f, p)
        }
        c.restore(); c.restore()

        p.style = Paint.Style.FILL; p.color = 0xFF8CC4FF.toInt()
        c.drawRoundRect(RectF(100f, 104f, 228f, 146f), 18f, 18f, p)
        p.color = 0xFFF8FAFC.toInt(); c.drawRoundRect(RectF(96f, 99f, 232f, 110f), 6f, 6f, p)
        p.style = Paint.Style.STROKE; p.strokeWidth = 1.4f; p.color = 0xFFBFDBFE.toInt()
        c.drawRoundRect(RectF(96f, 99f, 232f, 110f), 6f, 6f, p)

        for ((fx, fy) in listOf(112f to 101f, 126f to 99f, 142f to 101f, 158f to 98f, 172f to 101f, 186f to 99f)) {
            p.style = Paint.Style.FILL; p.color = Color.WHITE; c.drawCircle(fx, fy, 7.2f, p)
            p.style = Paint.Style.STROKE; p.strokeWidth = 1.2f; p.color = 0xFF93C5FD.toInt(); c.drawCircle(fx, fy, 7.2f, p)
        }
        p.style = Paint.Style.FILL
        c.save(); c.translate(206f, 95f + duckBob)
        p.color = 0xFFFFD43B.toInt(); c.drawOval(RectF(-8f, -3f, 8f, 6f), p); c.drawCircle(-4f, -5f, 4.5f, p)
        fill(c, p, "M-8,-5 l-4,1.5 l4,1.5 z", 0xFFFF8811.toInt())
        p.color = INK; c.drawCircle(-5.5f, -5.8f, 1f, p)
        c.restore()
    }

    private fun drawEat(c: Canvas, p: Paint, elapsedMs: Long, b: CatBreedSpec, overlayOnly: Boolean) {
        val nod = pingPong(elapsedMs, 700, -4f, 4.5f)
        val tail = pingPong(elapsedMs, 1300, -8f, 16f)
        val bob = pingPong(elapsedMs, 700, 0f, 1.8f)

        p.style = Paint.Style.FILL
        p.color = if (overlayOnly) Color.argb(40, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(118f, 141f, 224f, 150f), p)
        c.drawOval(RectF(66f, 141f, 118f, 149f), p)

        p.color = 0xFFE2E8F0.toInt(); c.drawRoundRect(RectF(66f, 128f, 90f, 140f), 5f, 5f, p)
        p.color = 0xFF93C5FD.toInt(); c.drawOval(RectF(69f, 127f, 87f, 133f), p)
        p.color = 0xFFD98A3C.toInt(); c.drawOval(RectF(86f, 128f, 112f, 137f), p)
        p.color = TOY; c.drawRoundRect(RectF(82f, 133f, 116f, 146f), 6f, 6f, p)
        p.color = 0xFF93C5FD.toInt(); c.drawRoundRect(RectF(84f, 132f, 114f, 137f), 3f, 3f, p)

        c.save(); c.rotate(tail, 206f, 128f)
        drawTail(c, p, b, "M204,128 C234,124 242,96 230,78 C226,72 220,76 224,82 C232,96 224,114 202,118 Z", "M203,124 C230,120 238,94 228,78", 13f)
        c.restore()

        ovalBrightOutline(c, p, RectF(128f, 98f + bob, 214f, 145f), b.fur)
        drawTorsoMarkings(c, p, b, true)
        p.color = pawColor(b)
        c.drawOval(RectF(132f, 134f, 154f, 146f), p)
        c.drawOval(RectF(180f, 134f, 206f, 146f), p)

        c.save(); c.translate(-6f, 14f + nod * 0.4f)
        val wc = if (overlayOnly) Color.argb(210, 120, 130, 145) else Color.argb(204, 255, 250, 243)
        drawHead(c, p, b, 122f, 100f, -12f + nod, -1.5f, 1.5f, true, wc, false)
        c.restore()

        val hy = 62f - ((elapsedMs % 1600) / 1600f) * 14f
        c.save(); c.translate(154f, hy); c.scale(0.8f, 0.8f)
        fill(c, p, "M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z", 0xFFFF7A90.toInt())
        c.restore()
    }

    private fun drawGroom(c: Canvas, p: Paint, elapsedMs: Long, b: CatBreedSpec, overlayOnly: Boolean) {
        val headRot = pingPong(elapsedMs, 1200, -9f, -1f)
        val pawRub = pingPong(elapsedMs, 1200, 108f, 130f)
        val tail = pingPong(elapsedMs, 2600, -10f, 8f)

        p.style = Paint.Style.FILL
        p.color = if (overlayOnly) Color.argb(40, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(98f, 140f, 228f, 152f), p)
        p.color = 0xFFFFE4C4.toInt(); c.drawOval(RectF(104f, 130f, 224f, 150f), p)
        p.color = 0xFFFFF3E4.toInt(); c.drawOval(RectF(112f, 128f, 216f, 145f), p)

        c.save(); c.rotate(tail, 198f, 132f)
        fill(c, p, "M196,132 C222,128 228,108 218,95 C214,90 208,94 211,99 C217,108 211,120 194,124 Z", tailColor(b))
        c.restore()

        ovalBrightOutline(c, p, RectF(126f, 94f, 204f, 143f), b.fur)
        drawTorsoMarkings(c, p, b, true)
        p.color = pawColor(b)
        c.drawOval(RectF(144f, 132f, 166f, 143f), p)
        c.drawOval(RectF(176f, 132f, 200f, 143f), p)

        c.save(); c.translate(4f, 2f)
        val wc = if (overlayOnly) Color.argb(210, 120, 130, 145) else Color.argb(204, 255, 250, 243)
        drawHead(c, p, b, 124f, 98f, headRot, -1f, 0f, true, wc, false)
        c.restore()

        c.save(); c.rotate(pawRub, 122f, 118f)
        p.color = if (b.pattern == BreedCoatPattern.POINT_MASK) b.furSecondary else b.fur
        c.drawRoundRect(RectF(116f, 114f, 128f, 144f), 6f, 6f, p)
        ovalBrightOutline(c, p, RectF(114.5f, 138f, 129.5f, 148f), pawColor(b))
        c.restore()
    }

    private fun drawHead(
        c: Canvas, p: Paint, b: CatBreedSpec,
        px: Float, py: Float, rot: Float,
        pupilX: Float, pupilY: Float,
        closedEyes: Boolean, whiskerCol: Int, hasBandage: Boolean,
    ) {
        val leftEar = if (b.pattern == BreedCoatPattern.CALICO || b.pattern == BreedCoatPattern.POINT_MASK) b.furSecondary else b.fur
        val rightEar = b.altRightEarColor ?: if (b.pattern == BreedCoatPattern.POINT_MASK) b.furSecondary else b.fur

        c.save()
        c.rotate(rot, px, py)

        when (b.earStyle) {
            BreedEarStyle.FOLDED -> {
                fill(c, p, "M96,80 C94,64 106,62 118,71 Z", leftEar)
                fill(c, p, "M130,71 C142,62 154,64 152,80 Z", rightEar)
            }
            BreedEarStyle.LARGE -> {
                fill(c, p, "M97,79 L98,46 L120,69 Z", leftEar)
                fill(c, p, "M102,73 L103,53 L114,68 Z", b.earInner)
                fill(c, p, "M128,69 L150,46 L151,79 Z", rightEar)
                fill(c, p, "M134,68 L145,53 L146,73 Z", b.earInner)
            }
            BreedEarStyle.TUFTED -> {
                fill(c, p, "M100,78 L102,48 L120,70 Z", leftEar)
                fill(c, p, "M104,72 L105,56 L114,68 Z", b.earInner)
                stroke(c, p, "M102,48 l-3,-5 M102,48 l2,-6", leftEar, 2f)
                fill(c, p, "M128,70 L146,48 L148,78 Z", rightEar)
                fill(c, p, "M134,68 L143,56 L144,72 Z", b.earInner)
                stroke(c, p, "M146,48 l3,-5 M146,48 l-2,-6", rightEar, 2f)
            }
            BreedEarStyle.ROUND -> {
                fill(c, p, "M100,77 C99,57 107,51 119,69 Z", leftEar)
                fill(c, p, "M104,72 C104,61 109,58 115,69 Z", b.earInner)
                fill(c, p, "M129,69 C141,51 149,57 148,77 Z", rightEar)
                fill(c, p, "M133,69 C139,58 144,61 144,72 Z", b.earInner)
            }
            BreedEarStyle.NORMAL -> {
                fill(c, p, "M100,78 L104,52 L120,70 Z", leftEar)
                fill(c, p, "M104,72 L106,59 L114,68 Z", b.earInner)
                fill(c, p, "M134,70 L148,52 L148,78 Z", rightEar)
                fill(c, p, "M138,68 L146,59 L145,72 Z", b.earInner)
            }
        }

        val hRect = when (b.bodyStyle) {
            BreedBodyStyle.CHUBBY -> RectF(90f, 64f, 158f, 117f)
            BreedBodyStyle.FLUFFY -> RectF(91f, 65f, 157f, 117f)
            BreedBodyStyle.SLEEK -> RectF(96f, 66f, 152f, 114f)
            BreedBodyStyle.NORMAL -> RectF(94f, 65f, 154f, 115f)
        }
        ovalBrightOutline(c, p, hRect, b.fur)

        if (b.hasRuff) {
            p.color = if (b.pattern == BreedCoatPattern.POINT_MASK && b.muzzle == b.furSecondary) 0xFFFFF8EE.toInt() else b.muzzle
            c.drawOval(RectF(96f, 98f, 152f, 120f), p)
        }

        when (b.pattern) {
            BreedCoatPattern.TABBY, BreedCoatPattern.CLASSIC_SWIRL ->
                stroke(c, p, "M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10", b.furSecondary, 2.8f)
            BreedCoatPattern.CALICO -> {
                p.color = b.furSecondary; c.drawOval(RectF(97f, 67f, 122f, 87f), p)
                p.color = b.muzzle; c.drawOval(RectF(127f, 67f, 150f, 86f), p)
            }
            BreedCoatPattern.COW -> { p.color = b.furSecondary; c.drawOval(RectF(124f, 66f, 151f, 88f), p) }
            BreedCoatPattern.TORTIE -> {
                p.color = b.furSecondary; c.drawOval(RectF(103f, 70f, 122f, 83f), p)
                p.color = b.muzzle; c.drawCircle(138f, 76f, 5f, p)
            }
            BreedCoatPattern.ROSETTE -> {
                stroke(c, p, "M114,68 q3,5 0,9 M124,67 v9 M134,68 q-3,5 0,9", b.furSecondary, 2.5f)
                p.color = b.furSecondary; c.drawCircle(104f, 78f, 3f, p); c.drawCircle(144f, 78f, 3f, p)
            }
            BreedCoatPattern.POINT_MASK -> {
                p.color = b.furSecondary; c.drawOval(RectF(101f, 76f, 147f, 108f), p)
                if (b.hasVBlaze) fill(c, p, "M124,78 L107,108 L141,108 Z", b.muzzle)
            }
            BreedCoatPattern.SPHYNX -> {
                val wCol = Color.argb(153, Color.red(b.furSecondary), Color.green(b.furSecondary), Color.blue(b.furSecondary))
                stroke(c, p, "M116,71 q8,3 16,0 M114,75 q10,3 20,0", wCol, 1.4f)
            }
            else -> if (b.id == "persian") {
                stroke(c, p, "M114,68 q3,4 0,7 M124,67 v7 M134,68 q-3,4 0,7", b.furSecondary, 2.2f)
            }
        }

        if (hasBandage) {
            c.save(); c.rotate(14f, 139f, 73f)
            p.color = 0xFFFFFAF5.toInt(); c.drawRoundRect(RectF(132f, 70f, 146f, 76f), 3f, 3f, p)
            p.color = 0xFFF04452.toInt(); c.drawCircle(139f, 73f, 1.4f, p)
            c.restore()
        }

        p.style = Paint.Style.FILL
        p.color = if (b.pattern == BreedCoatPattern.CALICO) Color.WHITE else b.muzzle
        c.drawOval(RectF(111f, 92f, 137f, 110f), p)

        if (closedEyes) {
            val lc = if (isDark(b.fur)) 0xFFE5E8EB.toInt() else INK
            stroke(c, p, "M106,88 q6,5 12,0 M130,88 q6,5 12,0", lc, 2.2f)
        } else {
            drawSingleEye(c, p, RectF(106f, 81f, 118f, 95f), b.eyeLeft, pupilX, pupilY)
            drawSingleEye(c, p, RectF(130f, 81f, 142f, 95f), b.eyeRight, pupilX, pupilY)
        }

        fill(c, p, "M121,97 h6 l-3,3 z", b.nose)
        val mc = if (b.pattern == BreedCoatPattern.POINT_MASK && !b.hasVBlaze && isDark(b.furSecondary)) 0xFFFDF2E9.toInt() else INK
        stroke(c, p, "M124,100 q-3,5 -7,3 M124,100 q3,5 7,3", mc, 1.4f)
        p.style = Paint.Style.FILL
        p.color = Color.argb(140, Color.red(b.cheek), Color.green(b.cheek), Color.blue(b.cheek))
        c.drawOval(RectF(98f, 95f, 108f, 101f), p)
        c.drawOval(RectF(140f, 95f, 150f, 101f), p)
        stroke(c, p, "M96,96 h-11 M96,100 l-10,3 M152,96 h11 M152,100 l10,3", whiskerCol, 1.1f)
        c.restore()
    }

    private fun drawSingleEye(c: Canvas, p: Paint, r: RectF, iris: Int, pupilX: Float, pupilY: Float) {
        p.style = Paint.Style.FILL
        p.color = iris
        c.drawOval(r, p)
        if (iris != INK) {
            p.style = Paint.Style.STROKE; p.strokeWidth = 1.2f; p.color = INK; c.drawOval(r, p)
            p.style = Paint.Style.FILL; p.color = INK
            val cx = r.centerX() + pupilX * 0.35f
            val cy = r.centerY() + pupilY * 0.35f
            c.drawOval(RectF(cx - 2.7f, cy - 4.3f, cx + 2.7f, cy + 4.3f), p)
        }
        p.color = Color.WHITE
        c.drawCircle(r.left + 4f + pupilX, r.top + 4f + pupilY, 2.1f, p)
    }

    private fun pingPong(elapsedMs: Long, periodMs: Int, from: Float, to: Float): Float {
        val half = periodMs / 2
        val cycle = elapsedMs % periodMs
        val frac = if (cycle < half) cycle.toFloat() / half else (periodMs - cycle).toFloat() / half
        return from + (to - from) * smooth(frac)
    }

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

    private val pathCache = ConcurrentHashMap<String, Path>()
    private fun path(d: String): Path = pathCache.getOrPut(d) { PathParser.createPathFromPathData(d) }

    private fun fill(c: Canvas, p: Paint, d: String, color: Int) {
        p.style = Paint.Style.FILL; p.color = color; c.drawPath(path(d), p)
    }

    private fun stroke(c: Canvas, p: Paint, d: String, color: Int, width: Float) {
        p.style = Paint.Style.STROKE; p.color = color; p.strokeWidth = width; p.strokeCap = Paint.Cap.ROUND
        c.drawPath(path(d), p); p.style = Paint.Style.FILL
    }

    private fun oval(c: Canvas, p: Paint, cx: Float, cy: Float, rx: Float, ry: Float, color: Int, rot: Float = 0f) {
        c.save(); c.rotate(rot); p.style = Paint.Style.FILL; p.color = color
        c.drawOval(RectF(cx - rx, cy - ry, cx + rx, cy + ry), p); c.restore()
    }
}
