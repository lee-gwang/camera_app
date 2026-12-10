package com.example.cat_cam.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import androidx.core.graphics.PathParser
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * 냥캠 치즈 애니메이션 렌더러 (위젯·잠금화면 알림·떠다니는 치즈 공용).
 * 네 가지 상태별 동작을 지원한다:
 * - [Mode.PLAY]: 깃털 낚싯대 + 앞발 쪽 털실 공을 치며 노는 치즈
 * - [Mode.SLEEP]: 포근한 방석 위에서 숨 쉬며 코풍선 불고 자는 치즈
 * - [Mode.WALK]: 초록 하네스를 차고 나비를 따라 네 발로 총총 산책하는 치즈
 * - [Mode.HOSPITAL]: 반투명 넥카라와 반창고를 붙이고 구급상자 옆에 얌전히 앉은 치즈
 */
object CatSceneRenderer {
    enum class Mode(val key: String, val badgeLabel: String) {
        PLAY("play", "놀이 중"),
        SLEEP("sleep", "꿀잠 중"),
        WALK("walk", "산책 중"),
        HOSPITAL("hospital", "진료 중"),
        HOME("home", "집 휴식"),
        BATH("bath", "목욕 중"),
        EAT("eat", "식사 중"),
        GROOM("groom", "세수 중");
    }

    fun modeOf(raw: String?): Mode = when (raw) {
        "walk", "산책", "산책 중" -> Mode.WALK
        "hospital", "병원", "병원에 있어요" -> Mode.HOSPITAL
        "sleep", "잠", "자는 중", "자리 비움" -> Mode.SLEEP
        "home", "집", "집에 있어요", "캣타워" -> Mode.HOME
        "bath", "목욕", "목욕 중", "샤워" -> Mode.BATH
        "eat", "밥", "간식", "식사" -> Mode.EAT
        "groom", "그루밍", "세수" -> Mode.GROOM
        else -> Mode.PLAY
    }

    private const val FUR = 0xFFFFA940.toInt()
    private const val FUR_DARK = 0xFFDF7E1B.toInt()
    private const val CREAM = 0xFFFFF5E6.toInt()
    private const val PINK = 0xFFFF95A8.toInt()
    private const val INK = 0xFF151B24.toInt()
    private const val TOY = 0xFF59A5FF.toInt()
    private const val TOY2 = 0xFF3182F6.toInt()

    /** 전체 카드 장면 기준 크기 (320x160). */
    const val WIDTH = 320f
    const val HEIGHT = 160f

    /** 배경 없는 오버레이(떠다니는 치즈) 전용 크기: x 48..264, y 20..156 영역. */
    const val OVERLAY_WIDTH = 216f
    const val OVERLAY_HEIGHT = 136f

    private const val NANO_W = 240f
    private const val NANO_H = 190f
    private val BODY_PART_NAMES = setOf(
        "head", "head_sleep", "torso", "tail", "leg_front", "leg_hind",
    )
    private val PROP_PART_NAMES = listOf(
        "wand", "ball", "butterfly", "medkit", "heart",
    )
    private val partsCache = ConcurrentHashMap<String, Bitmap>()
    private val loadedBreeds = ConcurrentHashMap.newKeySet<String>()
    @Volatile private var appAssetManager: android.content.res.AssetManager? = null
    @Volatile private var partsLoaded = false
    @Volatile private var activeNanoBreed = "cheese_tabby"

    fun ensurePartsLoaded(context: Context, breed: String = "cheese_tabby") {
        val am = context.applicationContext.assets
        appAssetManager = am
        if (!partsLoaded) {
            synchronized(this) {
                if (!partsLoaded) {
                    for (name in PROP_PART_NAMES) {
                        loadAssetBitmap(am, name, "flutter_assets/assets/cat_parts/$name.png")
                    }
                    ensureBreedLoadedLocked(am, "cheese_tabby")
                    if (partsCache.containsKey("cheese_tabby/torso") || partsCache.containsKey("torso")) {
                        partsLoaded = true
                    }
                }
            }
        }
        ensureBreedLoaded(breed)
    }

    private fun ensureBreedLoaded(breed: String) {
        val b = breed.ifBlank { "cheese_tabby" }
        if (loadedBreeds.contains(b)) return
        val am = appAssetManager ?: return
        synchronized(this) {
            ensureBreedLoadedLocked(am, b)
        }
    }

    private fun ensureBreedLoadedLocked(am: android.content.res.AssetManager, breed: String) {
        if (!loadedBreeds.add(breed)) return
        for (name in BODY_PART_NAMES) {
            loadAssetBitmap(am, "$breed/$name", "flutter_assets/assets/cat_parts/$breed/$name.png")
        }
    }

    private fun loadAssetBitmap(am: android.content.res.AssetManager, key: String, path: String) {
        runCatching {
            am.open(path).use { stream ->
                BitmapFactory.decodeStream(stream)?.let { partsCache[key] = it }
            }
        }
    }

    private fun getNanoPart(name: String): Bitmap? {
        if (name in BODY_PART_NAMES) {
            return partsCache["$activeNanoBreed/$name"]
                ?: partsCache["cheese_tabby/$name"]
                ?: partsCache[name]
        }
        return partsCache[name]
    }

    private fun hasNanoParts(breed: String): Boolean {
        ensureBreedLoaded(breed)
        val b = breed.ifBlank { "cheese_tabby" }
        return partsCache["$b/torso"] != null || partsCache["cheese_tabby/torso"] != null || partsCache["torso"] != null
    }

    fun renderCatFrame(
        elapsedMs: Long,
        confidence: Int,
        cameraLabel: String,
        mode: Mode = Mode.PLAY,
        scale: Float = 2f,
        skin: String = "nanobanana",
        breed: String = "cheese_tabby",
    ): Bitmap {
        val bmp = Bitmap.createBitmap((WIDTH * scale).toInt(), (HEIGHT * scale).toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(scale, scale)
        drawScene(c, Paint(Paint.ANTI_ALIAS_FLAG), elapsedMs, confidence, cameraLabel, mode, skin = skin, breed = breed)
        return bmp
    }

    /** 카드·위젯용 장면 (배경 + 상태별 치즈 애니메이션 + 감지 테두리 + 상단 정보). */
    fun drawScene(
        c: Canvas,
        p: Paint,
        elapsedMs: Long,
        confidence: Int,
        cameraLabel: String,
        mode: Mode = Mode.PLAY,
        skin: String = "nanobanana",
        breed: String = "cheese_tabby",
    ) {
        val w = WIDTH
        val h = HEIGHT
        p.reset()
        p.isAntiAlias = true

        val (bgTop, bgBottom) = when (mode) {
            Mode.PLAY -> 0xFF242D3B.toInt() to 0xFF181F29.toInt()
            Mode.SLEEP -> 0xFF1B2234.toInt() to 0xFF121724.toInt()
            Mode.WALK -> 0xFF1E332B.toInt() to 0xFF15241E.toInt()
            Mode.HOSPITAL -> 0xFF232D3B.toInt() to 0xFF19212C.toInt()
            Mode.HOME -> 0xFF2D2722.toInt() to 0xFF1D1916.toInt()
            Mode.BATH -> 0xFF1C2D3E.toInt() to 0xFF13202E.toInt()
            Mode.EAT -> 0xFF2B2836.toInt() to 0xFF1B1924.toInt()
            Mode.GROOM -> 0xFF2F2822.toInt() to 0xFF1E1A16.toInt()
        }
        p.shader = LinearGradient(0f, 0f, 0f, h, bgTop, bgBottom, Shader.TileMode.CLAMP)
        c.drawRect(0f, 0f, w, h, p)
        p.shader = null
        fill(c, p, "M230,0 L300,0 L260,110 L190,110 Z", Color.argb(14, 255, 255, 255))
        p.color = INK
        c.drawRect(0f, 138f, w, h, p)

        if (skin == "nanobanana" && hasNanoParts(breed)) {
            c.save()
            c.translate(69.6f, 23.0f)
            c.scale(0.72f, 0.72f)
            drawNanoActor(c, elapsedMs, mode, breed)
            c.restore()
        } else {
            VectorCatRenderer.drawActor(c, p, elapsedMs, mode, breed, overlayOnly = false)
        }

        // 은은한 스캔라인
        p.color = Color.argb(8, 255, 255, 255)
        var y = 0f
        while (y < h) {
            c.drawRect(0f, y, w, y + 1f, p)
            y += 3f
        }

        // 상태 라벨 테두리
        val box = RectF(56f, 34f, 246f, 151f)
        val accent = when (mode) {
            Mode.PLAY -> TOY2
            Mode.SLEEP -> 0xFF6B7CFF.toInt()
            Mode.WALK -> 0xFF2EB875.toInt()
            Mode.HOSPITAL -> 0xFFF04452.toInt()
            Mode.HOME -> 0xFFFF9F2E.toInt()
            Mode.BATH -> 0xFF3182F6.toInt()
            Mode.EAT -> 0xFFFF7A90.toInt()
            Mode.GROOM -> 0xFFF5A623.toInt()
        }
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1.5f
        p.color = accent
        c.drawRoundRect(box, 6f, 6f, p)
        p.style = Paint.Style.FILL
        p.textSize = 10f
        p.isFakeBoldText = true
        val label = "${mode.badgeLabel} · 고양이 $confidence%"
        val lw = p.measureText(label) + 10f
        c.drawRoundRect(RectF(box.left - 0.75f, box.top - 15f, box.left - 0.75f + lw, box.top), 4f, 4f, p)
        p.color = Color.WHITE
        c.drawText(label, box.left + 4.25f, box.top - 4f, p)
        p.isFakeBoldText = false

        p.color = Color.argb(191, 255, 255, 255)
        p.textSize = 9f
        c.drawText("냥캠 · $cameraLabel", 8f, 15f, p)
        val ts = SimpleDateFormat("yyyy.MM.dd HH:mm:ss", Locale.KOREA).format(Date())
        c.drawText(ts, w - 8f - p.measureText(ts), 15f, p)
    }

    /** 안드로이드 '떠다니는 치즈' 전용: 배경·테두리·글자 없이 투명 배경에 치즈와 소품만 그린다. */
    fun drawCharacterOnly(
        c: Canvas,
        p: Paint,
        elapsedMs: Long,
        mode: Mode = Mode.PLAY,
        skin: String = "nanobanana",
        breed: String = "cheese_tabby",
    ) {
        p.reset()
        p.isAntiAlias = true
        if (skin == "nanobanana" && hasNanoParts(breed)) {
            val s = min(OVERLAY_WIDTH / NANO_W, OVERLAY_HEIGHT / NANO_H)
            c.save()
            c.translate((OVERLAY_WIDTH - NANO_W * s) / 2f, (OVERLAY_HEIGHT - NANO_H * s) / 2f)
            c.scale(s, s)
            drawNanoActor(c, elapsedMs, mode, breed)
            c.restore()
            return
        }
        c.save()
        c.translate(-48f, -20f)
        VectorCatRenderer.drawActor(c, p, elapsedMs, mode, breed, overlayOnly = true)
        c.restore()
    }

    // ---------------- 0-NANO. 나노바나나 파츠 리깅 스킨 ----------------

    private val imgPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val darkLimbPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
        alpha = 214
        colorFilter = PorterDuffColorFilter(0x346B3A0A, PorterDuff.Mode.SRC_ATOP)
    }

    private fun drawNanoActor(c: Canvas, elapsedMs: Long, mode: Mode, breed: String = "cheese_tabby") {
        activeNanoBreed = breed.ifBlank { "cheese_tabby" }
        ensureBreedLoaded(activeNanoBreed)
        val t = elapsedMs / 1000f
        when (mode) {
            Mode.SLEEP -> drawNanoSleep(c, t)
            Mode.WALK -> drawNanoWalk(c, t, elapsedMs)
            Mode.HOSPITAL -> drawNanoHospital(c, t)
            Mode.HOME -> drawNanoHome(c, t)
            Mode.BATH -> drawNanoBath(c, t, elapsedMs)
            Mode.EAT -> drawNanoEat(c, t)
            Mode.GROOM -> drawNanoGroom(c, t)
            Mode.PLAY -> drawNanoPlay(c, t)
        }
    }

    private fun drawNanoPartPivoted(
        c: Canvas,
        name: String,
        worldPivotX: Float,
        worldPivotY: Float,
        drawW: Float,
        drawH: Float,
        pivotNormX: Float,
        pivotNormY: Float,
        rotDeg: Float,
        darken: Boolean = false,
    ) {
        val bmp = getNanoPart(name) ?: return
        val px = drawW * pivotNormX
        val py = drawH * pivotNormY
        c.save()
        c.translate(worldPivotX, worldPivotY)
        if (abs(rotDeg) > 0.001f) c.rotate(rotDeg)
        val dst = RectF(-px, -py, drawW - px, drawH - py)
        c.drawBitmap(bmp, Rect(0, 0, bmp.width, bmp.height), dst, if (darken) darkLimbPaint else imgPaint)
        c.restore()
    }

    private fun drawNanoTorso(c: Canvas, x: Float, y: Float, w: Float, h: Float, sx: Float, sy: Float) {
        val bmp = getNanoPart("torso") ?: return
        c.save()
        c.translate(x + w * 0.5f, y + h)
        c.scale(sx, sy)
        c.translate(-(x + w * 0.5f), -(y + h))
        c.drawBitmap(bmp, Rect(0, 0, bmp.width, bmp.height), RectF(x, y, x + w, y + h), imgPaint)
        c.restore()
    }

    private fun drawNanoPlay(c: Canvas, t: Float) {
        val tailRot = sin(t * 4.4f) * 14f
        val wandRot = -6f + sin(t * 2.8f) * 10f
        val armRaise = max(0f, sin(t * 5.0f))
        val armRot = armRaise * 50f
        val bodyBob = -abs(sin(t * 2.5f)) * 2.2f
        val headRot = sin(t * 2.5f) * 4f - armRaise * 3.5f
        val ballSlide = sin(t * 2.5f) * 8f
        val ballSpin = sin(t * 2.5f) * -35f

        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0x28191F28
        c.drawOval(RectF(86f, 159.5f, 202f, 176.5f), p)
        c.drawOval(RectF(42f + ballSlide, 163.5f, 82f + ballSlide, 174.5f), p)

        drawNanoPartPivoted(c, "wand", 20f, 82f, 64f, 68f, 0.14f, 0.88f, wandRot)
        drawNanoPartPivoted(c, "leg_front", 108f, 127f + bodyBob, 17f, 41f, 0.50f, 0.18f, 6f, darken = true)
        drawNanoPartPivoted(c, "tail", 184f, 122f + bodyBob, 40f, 52f, 0.18f, 0.88f, tailRot)
        drawNanoTorso(c, 85f, 96f + bodyBob, 114f, 60f, 1f, 1f)
        drawNanoPartPivoted(c, "leg_hind", 174f, 127f + bodyBob, 25f, 44f, 0.50f, 0.22f, -6f)
        drawNanoPartPivoted(c, "leg_front", 123f, 126f + bodyBob, 18f, 44f, 0.50f, 0.18f, armRot)
        drawNanoPartPivoted(c, "head", 110f, 108f + bodyBob, 100f, 81f, 0.52f, 0.86f, headRot)
        drawNanoPartPivoted(c, "ball", 62f + ballSlide, 155f, 42f, 30f, 0.42f, 0.50f, ballSpin)
    }

    private fun drawNanoSleep(c: Canvas, t: Float) {
        val breath = (sin(t * 2.0f) + 1f) * 0.5f
        val sx = 1f + breath * 0.024f
        val sy = 1f - breath * 0.028f
        val headNod = -3f + breath * 2.2f
        val tailRot = 72f + sin(t * 1.4f) * 4.5f

        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0x28191F28
        c.drawOval(RectF(38f, 158f, 214f, 180f), p)
        val cushion = RectF(42f, 124f, 210f, 172f)
        p.color = 0xFFCEE2FA.toInt()
        c.drawOval(cushion, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 2.0f
        p.color = 0xFFA6C1E0.toInt()
        c.drawOval(cushion, p)
        p.style = Paint.Style.FILL
        p.color = 0xFFEBF3FE.toInt()
        c.drawOval(RectF(52f, 127f, 200f, 159f), p)
        stroke(c, p, "M84,150 Q126,162 168,150", 0xFFB2CCEA.toInt(), 1.6f)

        drawNanoPartPivoted(c, "tail", 178f, 138f, 38f, 50f, 0.18f, 0.88f, tailRot)
        drawNanoTorso(c, 85f, 100f, 114f, 60f, sx, sy)
        drawNanoPartPivoted(c, "leg_front", 128f, 146f, 16f, 36f, 0.50f, 0.18f, 84f, darken = true)
        drawNanoPartPivoted(c, "leg_front", 142f, 148f, 16f, 36f, 0.50f, 0.18f, 86f)

        val hx = 108f
        val hy = 123f - breath * 1.6f
        drawNanoPartPivoted(c, "head_sleep", hx, hy, 100f, 81f, 0.52f, 0.86f, headNod)

        val bubR = 4.2f + breath * 4.2f
        val bx = hx - 20f - breath * 2.0f
        val by = hy - 14f - breath * 1.5f
        p.color = 0x91D2EAFF.toInt()
        c.drawCircle(bx, by, bubR, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1.2f
        p.color = 0xDCFFFFFF.toInt()
        c.drawCircle(bx, by, bubR, p)
        p.style = Paint.Style.FILL
        p.color = Color.WHITE
        c.drawCircle(bx - bubR * 0.3f, by - bubR * 0.3f, 1.4f, p)

        p.isFakeBoldText = true
        for ((x0, y0, offset, fs) in listOf(
            floatArrayOf(164f, 68f, 0f, 17f),
            floatArrayOf(184f, 48f, 0.5f, 13f),
        )) {
            val cyc = (t * 0.42f + offset) % 1f
            val alpha = (sin(cyc * PI) * 230).toInt().coerceIn(30, 230)
            p.color = Color.argb(alpha, 107, 124, 255)
            p.textSize = fs
            c.drawText("Z", x0 + cyc * 6f, y0 - cyc * 16f, p)
        }
        p.isFakeBoldText = false
    }

    private fun drawNanoWalk(c: Canvas, t: Float, ms: Long) {
        val phase = t * 7.2f
        val swing = sin(phase) * 24f
        val bob = -abs(sin(phase)) * 4.5f
        val tilt = cos(phase) * 2.2f
        val tailRot = -6f + sin(phase * 0.8f) * 12f

        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0x28191F28
        c.drawOval(RectF(80f, 160.5f, 200f, 177.5f), p)

        fun leaf(cx: Float, cy: Float, rx: Float, ry: Float, col: Int, deg: Float) {
            c.save()
            c.translate(cx, cy)
            c.rotate(deg)
            p.color = col
            c.drawOval(RectF(-rx, -ry, rx, ry), p)
            c.restore()
        }
        leaf(62f + ((ms / 15L) % 140L), 167f, 5.0f, 2.2f, 0xFF2EB875.toInt(), -15f)
        leaf(62f + (((ms + 1100L) / 15L) % 140L), 170f, 4.2f, 2.0f, 0xFF1F9A5C.toInt(), 14f)

        drawNanoPartPivoted(c, "leg_front", 104f, 127f + bob, 17f, 42f, 0.50f, 0.18f, swing, darken = true)
        drawNanoPartPivoted(c, "leg_hind", 158f, 125f + bob, 24f, 43f, 0.50f, 0.22f, -swing, darken = true)
        drawNanoPartPivoted(c, "tail", 184f, 114f + bob, 38f, 50f, 0.18f, 0.88f, tailRot)

        c.save()
        c.rotate(tilt, 142f, 124f + bob)
        drawNanoTorso(c, 85f, 92f + bob, 114f, 60f, 1f, 1f)
        val tx = 85f
        val ty = 92f + bob
        val strap = android.graphics.Path().apply {
            moveTo(tx + 12f, ty + 16f)
            cubicTo(tx + 20f, ty + 38f, tx + 34f, ty + 52f, tx + 50f, ty + 56f)
        }
        p.style = Paint.Style.STROKE
        p.strokeCap = Paint.Cap.ROUND
        p.strokeWidth = 7.0f
        p.color = 0xFF208C56.toInt()
        c.drawPath(strap, p)
        p.strokeWidth = 4.6f
        p.color = 0xFF2EB875.toInt()
        c.drawPath(strap, p)
        val bx = tx + 16f
        val by = ty + 36f
        p.style = Paint.Style.FILL
        p.color = 0xFFFFC233.toInt()
        c.drawCircle(bx, by, 5.5f, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1.6f
        p.color = 0xFFB87400.toInt()
        c.drawCircle(bx, by, 5.5f, p)
        p.style = Paint.Style.FILL
        p.color = 0xFF8C5200.toInt()
        c.drawCircle(bx, by + 1.5f, 1.4f, p)
        c.restore()

        drawNanoPartPivoted(c, "leg_front", 124f, 127f + bob, 18f, 44f, 0.50f, 0.18f, -swing)
        drawNanoPartPivoted(c, "leg_hind", 174f, 126f + bob, 25f, 44f, 0.50f, 0.22f, swing)
        drawNanoPartPivoted(c, "head", 109f, 103f + bob * 0.85f, 100f, 81f, 0.52f, 0.86f, sin(phase) * 3.5f)

        val bfx = 44f + sin(t * 2.8f) * 6f
        val bfy = 44f + cos(t * 3.6f) * 7f
        val wingFlap = 0.48f + 0.52f * abs(sin(t * 14f))
        partsCache["butterfly"]?.let { bf ->
            c.save()
            c.translate(bfx, bfy)
            c.scale(wingFlap, 1f)
            c.drawBitmap(bf, Rect(0, 0, bf.width, bf.height), RectF(-18f, -18f, 18f, 18f), imgPaint)
            c.restore()
        }
    }

    private fun drawNanoHospital(c: Canvas, t: Float) {
        val breath = (sin(t * 2.2f) + 1f) * 0.5f
        val headRot = sin(t * 1.9f) * 3.8f
        val tailRot = -8f + sin(t * 2.2f) * 5f
        val heartScale = 0.90f + 0.14f * sin(t * 4.5f)
        val heartBob = sin(t * 2.4f) * 3.5f

        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0x28191F28
        c.drawOval(RectF(86f, 159.5f, 202f, 176.5f), p)
        c.drawOval(RectF(24f, 160f, 72f, 172f), p)

        partsCache["medkit"]?.let { med ->
            c.drawBitmap(med, Rect(0, 0, med.width, med.height), RectF(26f, 118f, 70f, 170f), imgPaint)
        }

        val headPx = 112f
        val headPy = 109f
        val coneBack = RectF(headPx - 58f, headPy - 75f, headPx + 54f, headPy + 7f)
        c.save()
        c.rotate(headRot, headPx, headPy)
        p.color = 0x30CBE6FF
        c.drawOval(coneBack, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 2.0f
        p.color = 0xD959A5FF.toInt()
        c.drawOval(coneBack, p)
        p.style = Paint.Style.FILL
        c.restore()

        drawNanoPartPivoted(c, "leg_front", 110f, 128f, 17f, 41f, 0.50f, 0.18f, 4f, darken = true)
        drawNanoPartPivoted(c, "tail", 184f, 124f, 38f, 50f, 0.18f, 0.88f, tailRot)
        drawNanoTorso(c, 87f, 98f, 112f, 59f, 1f + breath * 0.012f, 1f - breath * 0.014f)
        drawNanoPartPivoted(c, "leg_hind", 174f, 128f, 25f, 44f, 0.50f, 0.22f, -6f)
        drawNanoPartPivoted(c, "leg_front", 125f, 127f, 18f, 44f, 0.50f, 0.18f, -4f)

        c.save()
        c.rotate(headRot, headPx, headPy)
        drawNanoPartPivoted(c, "head", headPx, headPy, 100f, 81f, 0.52f, 0.86f, 0f)

        c.save()
        c.rotate(16f, headPx + 14f, headPy - 56f)
        val band = RectF(headPx + 3f, headPy - 62f, headPx + 25f, headPy - 52f)
        p.color = 0xFFFFF8EC.toInt()
        c.drawRoundRect(band, 4f, 4f, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1.6f
        p.color = 0xFFC98A52.toInt()
        c.drawRoundRect(band, 4f, 4f, p)
        p.style = Paint.Style.FILL
        p.color = 0xFFF04452.toInt()
        c.drawRoundRect(RectF(headPx + 12.5f, headPy - 59.5f, headPx + 15.5f, headPy - 54.5f), 1f, 1f, p)
        c.drawRoundRect(RectF(headPx + 11.5f, headPy - 58.5f, headPx + 16.5f, headPy - 55.5f), 1f, 1f, p)
        c.restore()

        val frontCollar = android.graphics.Path().apply {
            moveTo(headPx - 54f, headPy - 20f)
            cubicTo(headPx - 36f, headPy + 12f, headPx + 30f, headPy + 12f, headPx + 48f, headPy - 20f)
            lineTo(headPx + 34f, headPy - 12f)
            cubicTo(headPx + 20f, headPy + 2f, headPx - 24f, headPy + 2f, headPx - 38f, headPy - 12f)
            close()
        }
        p.color = 0x5EBFE0FF
        c.drawPath(frontCollar, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 2.0f
        p.color = 0xD959A5FF.toInt()
        c.drawPath(frontCollar, p)
        p.style = Paint.Style.FILL
        c.restore()

        drawNanoPartPivoted(c, "heart", 186f, 42f + heartBob, 24f * heartScale, 22f * heartScale, 0.5f, 0.5f, 0f)
    }

    private fun drawNanoHome(c: Canvas, t: Float) {
        val tailRot = 68f + sin(t * 2.0f) * 8f
        val pomRot = sin(t * 2.4f) * 10f
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0x28191F28
        c.drawOval(RectF(47f, 165f, 217f, 183f), p)
        p.color = 0xFFD6A87C.toInt(); c.drawRoundRect(RectF(52f, 160f, 212f, 174f), 6f, 6f, p)
        p.color = 0xFFC49263.toInt(); c.drawRoundRect(RectF(78f, 126f, 94f, 162f), 3f, 3f, p); c.drawRoundRect(RectF(172f, 126f, 188f, 162f), 3f, 3f, p)
        p.color = 0xFFD6A87C.toInt(); c.drawRoundRect(RectF(56f, 114f, 212f, 128f), 6f, 6f, p)
        p.color = 0xFFF5EBDC.toInt(); c.drawRoundRect(RectF(56f, 110f, 212f, 118f), 4f, 4f, p)
        c.save(); c.rotate(pomRot, 200f, 126f)
        p.color = 0xFF9CA3AF.toInt(); p.strokeWidth = 1.6f; c.drawLine(200f, 126f, 200f, 146f, p)
        p.color = 0xFF59A5FF.toInt(); c.drawCircle(200f, 150f, 6.5f, p)
        c.restore()
        drawNanoPartPivoted(c, "tail", 178f, 98f, 38f, 50f, 0.18f, 0.88f, tailRot)
        drawNanoTorso(c, 82f, 60f, 114f, 60f, 1f, 1f)
        drawNanoPartPivoted(c, "leg_front", 102f, 108f, 16f, 36f, 0.50f, 0.18f, 80f, darken = true)
        drawNanoPartPivoted(c, "leg_front", 120f, 110f, 16f, 36f, 0.50f, 0.18f, 84f)
        drawNanoPartPivoted(c, "head", 108f, 76f, 100f, 81f, 0.52f, 0.86f, sin(t * 1.5f) * 2.5f)
    }

    private fun drawNanoBath(c: Canvas, t: Float, ms: Long) {
        val tilt = sin(t * 2.5f) * 4f
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0x28191F28
        c.drawOval(RectF(50f, 165f, 214f, 183f), p)
        stroke(c, p, "M24,36 L44,36 L58,48", 0xFF94A3B8.toInt(), 4.5f)
        c.save(); c.translate(62f, 52f); c.rotate(-30f)
        p.color = 0xFFCBD5E1.toInt(); c.drawRoundRect(RectF(-10f, -5f, 10f, 5f), 4f, 4f, p); c.restore()
        for (i in 0 until 4) {
            val cyc = ((ms + i * 175L) % 700L) / 700f
            p.color = Color.argb(((1f - cyc) * 210).toInt().coerceIn(40, 210), 96, 185, 255)
            val dx = 66f + i * 9f + cyc * 14f; val dy = 60f + cyc * 48f
            c.drawOval(RectF(dx - 1.7f, dy - 3.1f, dx + 1.7f, dy + 3.1f), p)
        }
        drawNanoTorso(c, 84f, 72f, 110f, 58f, 1f, 1f)
        drawNanoPartPivoted(c, "head", 110f, 86f, 100f, 81f, 0.52f, 0.86f, tilt)
        for ((fx, fy) in listOf(100f to 26f, 110f to 22f, 120f to 26f)) {
            p.style = Paint.Style.FILL; p.color = Color.WHITE; c.drawCircle(fx, fy, 7.5f, p)
            p.style = Paint.Style.STROKE; p.strokeWidth = 1.3f; p.color = 0xFF93C5FD.toInt(); c.drawCircle(fx, fy, 7.5f, p)
        }
        p.style = Paint.Style.FILL; p.color = 0xFF8CC4FF.toInt()
        c.drawRoundRect(RectF(56f, 114f, 210f, 168f), 20f, 20f, p)
        p.color = 0xFFF8FAFC.toInt(); c.drawRoundRect(RectF(50f, 108f, 216f, 122f), 7f, 7f, p)
        for (fx in listOf(72f, 92f, 112f, 134f, 156f)) {
            p.style = Paint.Style.FILL; p.color = Color.WHITE; c.drawCircle(fx, 110f, 8.5f, p)
            p.style = Paint.Style.STROKE; p.strokeWidth = 1.3f; p.color = 0xFF93C5FD.toInt(); c.drawCircle(fx, 110f, 8.5f, p)
        }
        p.style = Paint.Style.FILL; p.color = 0xFFFFD43B.toInt()
        c.drawOval(RectF(176f, 100f, 198f, 112f), p); c.drawCircle(182f, 98f, 5.5f, p)
    }

    private fun drawNanoEat(c: Canvas, t: Float) {
        val nod = sin(t * 7f) * 5f
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0x28191F28; c.drawOval(RectF(86f, 159.5f, 202f, 176.5f), p)
        p.color = 0xFFD98A3C.toInt(); c.drawOval(RectF(40f, 146f, 76f, 160f), p)
        p.color = 0xFF59A5FF.toInt(); c.drawRoundRect(RectF(36f, 152f, 80f, 170f), 7f, 7f, p)
        drawNanoPartPivoted(c, "leg_front", 108f, 127f, 17f, 41f, 0.50f, 0.18f, 6f, darken = true)
        drawNanoPartPivoted(c, "tail", 184f, 122f, 40f, 52f, 0.18f, 0.88f, sin(t * 5.2f) * 14f)
        drawNanoTorso(c, 85f, 98f, 114f, 60f, 1f, 1f)
        drawNanoPartPivoted(c, "leg_hind", 174f, 127f, 25f, 44f, 0.50f, 0.22f, -6f)
        drawNanoPartPivoted(c, "leg_front", 123f, 126f, 18f, 44f, 0.50f, 0.18f, -8f)
        drawNanoPartPivoted(c, "head", 96f, 126f + nod * 0.4f, 100f, 81f, 0.52f, 0.86f, -14f + nod)
        drawNanoPartPivoted(c, "heart", 142f, 42f - ((t * 14f) % 14f), 18f, 16f, 0.5f, 0.5f, 0f)
    }

    private fun drawNanoGroom(c: Canvas, t: Float) {
        val pawRub = 112f + sin(t * 5.2f) * 10f
        val headRot = -6f + sin(t * 5.2f) * 4f
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0x28191F28; c.drawOval(RectF(58f, 161f, 206f, 179f), p)
        p.color = 0xFFFFE4C4.toInt(); c.drawOval(RectF(64f, 140f, 200f, 168f), p)
        drawNanoPartPivoted(c, "tail", 180f, 134f, 38f, 50f, 0.18f, 0.88f, 64f + sin(t * 2f) * 6f)
        drawNanoTorso(c, 86f, 98f, 112f, 58f, 1f, 1f)
        drawNanoPartPivoted(c, "leg_hind", 170f, 128f, 25f, 44f, 0.50f, 0.22f, -6f)
        drawNanoPartPivoted(c, "head_sleep", 110f, 108f, 100f, 81f, 0.52f, 0.86f, headRot)
        drawNanoPartPivoted(c, "leg_front", 118f, 124f, 18f, 42f, 0.50f, 0.18f, pawRub)
    }

    // ---------------- 1. 놀고 있는 치즈 (앞발 쪽 공 + 깃털 낚싯대) ----------------

    private fun drawPlayCat(c: Canvas, p: Paint, elapsedMs: Long, overlayOnly: Boolean) {
        val tail = pingPong(elapsedMs, 1600, -8f, 14f)
        val wand = pingPong(elapsedMs, 2400, -9f, 13f)
        val pupilX = pingPong(elapsedMs, 2400, -1.8f, 1.2f)
        val pupilY = pingPong(elapsedMs, 2400, -1f, -2f)
        // 앞발(왼쪽, x≈120) 바로 앞에서 공이 통통 굴러다닌다
        val ballX = pingPong(elapsedMs, 2400, 72f, 98f)
        val ballSpin = pingPong(elapsedMs, 2400, -210f, 0f)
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

        p.color = if (overlayOnly) Color.argb(42, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(108f, 140f, 228f, 151f), p)
        c.drawOval(RectF(ballX - 9f, 143f, ballX + 9f, 149f), p)

        // 낚싯대 장난감 (왼쪽 앞발 위)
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
        drawCatHead(
            c, p,
            pivotX = 122f, pivotY = 100f, rot = head,
            pupilX = pupilX, pupilY = pupilY,
            closedEyes = false,
            whiskerColor = if (overlayOnly) Color.argb(220, 120, 130, 145) else Color.argb(204, 255, 250, 243),
        )

        // 앞발 바로 앞 털실 공 (머리와 앞발 앞에 자연스럽게 보이도록 배치)
        c.save()
        c.translate(ballX, 145f)
        c.rotate(ballSpin)
        p.color = TOY
        c.drawCircle(0f, -9f, 9f, p)
        stroke(c, p, "M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1", 0xFF2563EB.toInt(), 1.4f)
        c.restore()
    }

    // ---------------- 2. 자는 치즈 (방석 + 숨쉬기 + 코풍선 + Zzz) ----------------

    private fun drawSleepCat(c: Canvas, p: Paint, elapsedMs: Long) {
        val breath = pingPong(elapsedMs, 3200, 0f, 1f)
        val tail = pingPong(elapsedMs, 3800, -24f, -15f)
        val zFloat = (elapsedMs % 2800).toFloat() / 2800f

        // 포근한 방석
        p.color = Color.argb(45, 20, 26, 36)
        c.drawOval(RectF(80f, 137f, 244f, 152f), p)
        p.color = 0xFFCFD9E6.toInt()
        c.drawOval(RectF(84f, 128f, 240f, 150f), p)
        p.color = 0xFFEBF1F8.toInt()
        c.drawOval(RectF(91f, 126f, 233f, 145f), p)

        // 감아 내린 꼬리
        c.save()
        c.rotate(tail, 206f, 132f)
        fill(c, p, "M204,132 C232,130 240,108 228,94 C224,89 218,93 221,98 C227,108 221,121 202,124 Z", FUR)
        c.restore()

        // 숨 쉬며 오르내리는 웅크린 몸통
        p.color = FUR
        c.drawOval(RectF(124f, 98f - breath * 2.8f, 218f, 143f), p)
        stroke(
            c, p,
            "M150,${107f - breath * 2f} q8,-5 16,0 M170,${104f - breath * 2.4f} q8,-5 16,0 M190,${108f - breath * 2f} q6,-4 12,0",
            FUR_DARK, 3f,
        )

        // 턱 아래 모은 앞발
        p.color = CREAM
        c.drawOval(RectF(108f, 131f, 130f, 142f), p)
        c.drawOval(RectF(132f, 132f, 152f, 142f), p)

        // 방석에 기댄 머리 (감은 눈)
        c.save()
        c.translate(4f, 10f - breath * 1.0f)
        drawCatHead(
            c, p,
            pivotX = 122f, pivotY = 100f, rot = -7f,
            pupilX = 0f, pupilY = 0f,
            closedEyes = true,
            whiskerColor = Color.argb(200, 140, 150, 165),
        )
        // 코풍선
        val bubbleR = 2.4f + breath * 3.6f
        val bx = 104f - breath * 2f
        val by = 99f - breath * 1.5f
        p.color = Color.argb(135, 210, 234, 255)
        c.drawCircle(bx, by, bubbleR, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1.1f
        p.color = Color.argb(210, 255, 255, 255)
        c.drawCircle(bx, by, bubbleR, p)
        p.style = Paint.Style.FILL
        p.color = Color.WHITE
        c.drawCircle(bx - bubbleR * 0.32f, by - bubbleR * 0.32f, 1.1f, p)
        c.restore()

        // 둥실 떠오르는 Z z
        val z1Y = 58f - zFloat * 14f
        val z1Alpha = ((1f - abs(zFloat * 2f - 1f)) * 230f).toInt().coerceIn(40, 230)
        stroke(
            c, p,
            "M158,$z1Y h9 l-9,9 h9",
            Color.argb(z1Alpha, 107, 124, 255),
            2.3f,
        )
        val z2Phase = ((elapsedMs + 1400) % 2800).toFloat() / 2800f
        val z2Y = 46f - z2Phase * 12f
        val z2Alpha = ((1f - abs(z2Phase * 2f - 1f)) * 210f).toInt().coerceIn(30, 210)
        stroke(
            c, p,
            "M174,$z2Y h6.5 l-6.5,6.5 h6.5",
            Color.argb(z2Alpha, 120, 165, 255),
            1.9f,
        )
    }

    // ---------------- 3. 산책 중인 치즈 (초록 하네스 + 총총걸음 + 나비·나뭇잎) ----------------

    private fun drawWalkCat(c: Canvas, p: Paint, elapsedMs: Long, overlayOnly: Boolean) {
        val phase = ((elapsedMs % 860).toDouble() / 860.0) * 2.0 * PI
        val swing = (sin(phase) * 21.0).toFloat()
        val bob = (-abs(sin(phase)) * 4.0).toFloat()
        val tail = pingPong(elapsedMs, 860, 6f, 18f)

        // 발 아래 그림자 + 지나가는 풀잎
        p.color = if (overlayOnly) Color.argb(40, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(110f, 142f, 222f, 150f), p)

        val leaf1X = 92f + ((elapsedMs / 18L) % 145L).toFloat()
        val leaf2X = 92f + (((elapsedMs + 1300L) / 18L) % 145L).toFloat()
        oval(c, p, leaf1X, 145f, 4.5f, 2.2f, 0xFF2EB875.toInt(), -15f)
        oval(c, p, leaf2X, 147f, 3.8f, 1.9f, 0xFF5CD699.toInt(), 12f)

        // 뒤쪽 다리 두 개 (엇갈림)
        drawWalkLeg(c, p, x = 140f, y = 122f + bob, angle = swing, dark = true)
        drawWalkLeg(c, p, x = 186f, y = 122f + bob, angle = -swing, dark = true)

        // 바짝 세운 신난 꼬리
        c.save()
        c.translate(0f, bob)
        c.rotate(tail, 204f, 112f)
        fill(c, p, "M202,114 C224,104 236,74 226,55 C222,49 215,53 218,60 C224,74 216,96 200,104 Z", FUR)
        c.restore()

        // 몸통 + 초록 산책 하네스·방울
        c.save()
        c.translate(0f, bob)
        p.color = FUR
        c.drawOval(RectF(126f, 92f, 212f, 136f), p)
        stroke(c, p, "M150,100 q8,-5 16,0 M170,97 q8,-5 16,0 M190,101 q6,-4 12,0", FUR_DARK, 3f)
        // 초록 하네스 줄
        stroke(c, p, "M134,98 C132,114 136,126 146,132 M148,94 C150,112 148,124 144,132", 0xFF2EB875.toInt(), 3.6f)
        p.color = 0xFFFFC233.toInt()
        c.drawCircle(131f, 118f, 3.6f, p)
        p.color = 0xFFB87400.toInt()
        c.drawCircle(131f, 118.5f, 1.1f, p)
        c.restore()

        // 앞쪽 다리 두 개 (엇갈림)
        drawWalkLeg(c, p, x = 128f, y = 122f + bob, angle = -swing, dark = false)
        drawWalkLeg(c, p, x = 196f, y = 122f + bob, angle = swing, dark = false)

        // 신나게 앞을 보는 머리
        c.save()
        c.translate(0f, bob * 0.85f)
        drawCatHead(
            c, p,
            pivotX = 122f, pivotY = 98f, rot = 3f,
            pupilX = -1.6f, pupilY = -1.2f,
            closedEyes = false,
            whiskerColor = if (overlayOnly) Color.argb(220, 120, 130, 145) else Color.argb(204, 255, 250, 243),
        )
        c.restore()

        // 앞에서 팔랑이는 나비
        val bx = 68f + (sin(elapsedMs / 360.0) * 5.0).toFloat()
        val by = 62f + (cos(elapsedMs / 280.0) * 6.0).toFloat()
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

    private fun drawWalkLeg(c: Canvas, p: Paint, x: Float, y: Float, angle: Float, dark: Boolean) {
        c.save()
        c.rotate(angle, x + 5.5f, y)
        p.color = if (dark) FUR_DARK else FUR
        c.drawRoundRect(RectF(x, y, x + 11f, y + 23f), 5.5f, 5.5f, p)
        p.color = CREAM
        c.drawOval(RectF(x - 1f, y + 18f, x + 12f, y + 25f), p)
        c.restore()
    }

    // ---------------- 4. 병원 간 치즈 (넥카라 + 반창고 + 구급상자 + 하트) ----------------

    private fun drawHospitalCat(c: Canvas, p: Paint, elapsedMs: Long, overlayOnly: Boolean) {
        val tail = pingPong(elapsedMs, 2600, -12f, 2f)
        val head = pingPong(elapsedMs, 3000, -2.5f, 3.5f)
        val pupilX = pingPong(elapsedMs, 3000, -1.8f, 1.5f)
        val blink = (elapsedMs % 2800L) in 2620L..2780L
        val heartPulse = pingPong(elapsedMs, 1200, 0.9f, 1.14f)
        val heartBob = pingPong(elapsedMs, 1800, -3f, 3f)

        p.color = if (overlayOnly) Color.argb(42, 25, 31, 40) else Color.argb(64, 0, 0, 0)
        c.drawOval(RectF(118f, 141f, 218f, 150f), p)
        c.drawOval(RectF(58f, 142f, 92f, 149f), p)

        // 왼쪽 앞 귀여운 구급상자
        p.color = 0xFFD0D8E4.toInt()
        c.drawRoundRect(RectF(69f, 112f, 81f, 120f), 3f, 3f, p)
        p.color = 0xFFF2F5FA.toInt()
        c.drawRoundRect(RectF(59f, 117f, 91f, 144f), 6f, 6f, p)
        p.color = 0xFFDCE3EE.toInt()
        c.drawRoundRect(RectF(59f, 136f, 91f, 144f), 5f, 5f, p)
        p.color = 0xFFF04452.toInt()
        c.drawRoundRect(RectF(73f, 123.5f, 77f, 136.5f), 1.5f, 1.5f, p)
        c.drawRoundRect(RectF(68.5f, 128f, 81.5f, 132f), 1.5f, 1.5f, p)

        // 살짝 말고 앉은 꼬리
        c.save()
        c.rotate(tail, 198f, 134f)
        fill(c, p, "M196,134 C222,132 228,112 218,98 C214,93 208,97 211,102 C217,112 211,124 194,126 Z", FUR)
        c.restore()

        // 얌전히 앉은 몸통 + 가지런히 모은 두 앞발
        p.color = FUR
        c.drawOval(RectF(126f, 98f, 202f, 146f), p)
        p.color = CREAM
        c.drawOval(RectF(140f, 108f, 174f, 142f), p)
        c.drawOval(RectF(124f, 135f, 143f, 146f), p)
        c.drawOval(RectF(146f, 135f, 165f, 146f), p)

        // 넥카라 뒤쪽 반투명 원뿔
        c.save()
        c.rotate(head, 126f, 98f)
        p.color = Color.argb(115, 196, 224, 255)
        c.drawOval(RectF(82f, 54f, 170f, 122f), p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1.8f
        p.color = Color.argb(190, 106, 174, 255)
        c.drawOval(RectF(82f, 54f, 170f, 122f), p)
        p.style = Paint.Style.FILL
        c.restore()

        // 머리 + 이마 미니 반창고
        drawCatHead(
            c, p,
            pivotX = 126f, pivotY = 98f, rot = head,
            pupilX = pupilX, pupilY = -0.8f,
            closedEyes = blink,
            whiskerColor = Color.argb(200, 135, 148, 165),
            hasBandage = true,
        )

        // 넥카라 앞쪽 턱 감싸는 반투명 테
        c.save()
        c.rotate(head, 126f, 98f)
        fill(
            c, p,
            "M90,98 C100,122 150,122 160,98 L149,104 C139,116 111,116 101,104 Z",
            Color.argb(165, 225, 240, 255),
        )
        stroke(c, p, "M90,98 C100,122 150,122 160,98", Color.argb(210, 96, 168, 255), 1.6f)
        c.restore()

        // 두근두근 회복 하트
        c.save()
        c.translate(172f, 52f + heartBob)
        c.scale(heartPulse, heartPulse)
        fill(
            c, p,
            "M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z",
            0xFFF04452.toInt(),
        )
        c.restore()
    }

    // ---------------- 공통 고양이 얼굴 ----------------

    private fun drawCatHead(
        c: Canvas,
        p: Paint,
        pivotX: Float,
        pivotY: Float,
        rot: Float,
        pupilX: Float,
        pupilY: Float,
        closedEyes: Boolean,
        whiskerColor: Int,
        hasBandage: Boolean = false,
    ) {
        c.save()
        c.rotate(rot, pivotX, pivotY)
        fill(c, p, "M100,78 L104,52 L120,70 Z", FUR)
        fill(c, p, "M104,72 L106,59 L114,68 Z", PINK)
        fill(c, p, "M134,70 L148,52 L148,78 Z", FUR)
        fill(c, p, "M138,68 L146,59 L145,72 Z", PINK)
        p.color = FUR
        c.drawOval(RectF(94f, 65f, 154f, 115f), p)
        stroke(c, p, "M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10", FUR_DARK, 3f)

        if (hasBandage) {
            c.save()
            c.rotate(14f, 139f, 73f)
            p.color = 0xFFFFFAF5.toInt()
            c.drawRoundRect(RectF(132f, 70f, 146f, 76f), 3f, 3f, p)
            p.color = 0xFFF04452.toInt()
            c.drawCircle(139f, 73f, 1.4f, p)
            c.restore()
        }

        p.color = CREAM
        c.drawOval(RectF(111f, 92f, 137f, 110f), p)

        if (closedEyes) {
            stroke(c, p, "M106,88 q6,5 12,0 M130,88 q6,5 12,0", INK, 2.2f)
        } else {
            p.color = INK
            c.drawOval(RectF(106f, 81f, 118f, 95f), p)
            c.drawOval(RectF(130f, 81f, 142f, 95f), p)
            p.color = Color.WHITE
            c.drawCircle(110f + pupilX, 85f + pupilY, 2.2f, p)
            c.drawCircle(134f + pupilX, 85f + pupilY, 2.2f, p)
        }

        fill(c, p, "M121,97 h6 l-3,3 z", 0xFFFF7A90.toInt())
        stroke(c, p, "M124,100 q-3,5 -7,3 M124,100 q3,5 7,3", INK, 1.4f)
        p.color = Color.argb(140, 255, 159, 178)
        c.drawOval(RectF(98f, 95f, 108f, 101f), p)
        c.drawOval(RectF(140f, 95f, 150f, 101f), p)
        stroke(c, p, "M96,96 h-11 M96,100 l-10,3 M152,96 h11 M152,100 l10,3", whiskerColor, 1.1f)
        c.restore()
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
            val t0 = times[i]
            val t1 = times[i + 1]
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

    private val pathCache = java.util.concurrent.ConcurrentHashMap<String, android.graphics.Path>()
    private fun path(d: String) = pathCache.getOrPut(d) { PathParser.createPathFromPathData(d) }

    private fun fill(c: Canvas, p: Paint, d: String, color: Int) {
        p.style = Paint.Style.FILL
        p.color = color
        c.drawPath(path(d), p)
    }

    private fun stroke(c: Canvas, p: Paint, d: String, color: Int, width: Float) {
        p.style = Paint.Style.STROKE
        p.color = color
        p.strokeWidth = width
        p.strokeCap = Paint.Cap.ROUND
        c.drawPath(path(d), p)
        p.style = Paint.Style.FILL
    }

    private fun oval(c: Canvas, p: Paint, cx: Float, cy: Float, rx: Float, ry: Float, color: Int, rot: Float = 0f) {
        c.save()
        c.rotate(rot)
        p.style = Paint.Style.FILL
        p.color = color
        c.drawOval(RectF(cx - rx, cy - ry, cx + rx, cy + ry), p)
        c.restore()
    }
}
