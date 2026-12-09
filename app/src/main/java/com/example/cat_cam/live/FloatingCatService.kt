package com.example.cat_cam.live

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Outline
import android.graphics.Paint
import android.graphics.PixelFormat
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import android.provider.Settings
import android.view.Choreographer
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewOutlineProvider
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.example.cat_cam.MainActivity
import com.example.cat_cam.R
import com.example.cat_cam.ui.CatSceneRenderer
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlin.math.abs
import kotlin.math.sin

/**
 * 어떤 앱을 쓰든 화면 위를 돌아다니는 "치즈 캠" 작은 창 (다른 앱 위에 표시 권한).
 *
 * 목업 장면(배경·장난감·감지 박스 포함)을 매 프레임 그대로 그린 카드가
 * 화면 가장자리 사이를 통통 튀며 왔다갔다 걸어다닌다.
 * - 끌어서 옮기기: 놓은 자리에서 다시 걸어다님
 * - 탭: 앱 열기
 * - 길게 누르기: 끄기
 */
class FloatingCatService : Service() {

    companion object {
        private const val CHANNEL_ID = "floating_cat"
        private const val NOTIFICATION_ID = 4242
        private const val ACTION_STOP = "com.example.cat_cam.FLOATING_CAT_STOP"

        private val _running = MutableStateFlow(false)
        val running: StateFlow<Boolean> = _running

        fun canDraw(context: Context): Boolean =
            Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(context)

        /** "다른 앱 위에 표시" 설정 화면. */
        fun permissionIntent(context: Context): Intent =
            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${context.packageName}"))

        fun start(context: Context) {
            if (!canDraw(context)) return
            ContextCompat.startForegroundService(context, Intent(context, FloatingCatService::class.java))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, FloatingCatService::class.java))
        }
    }

    private lateinit var wm: WindowManager
    private var view: FloatingCatView? = null
    private lateinit var params: WindowManager.LayoutParams

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP || !canDraw(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        ServiceCompat.startForeground(
            this, NOTIFICATION_ID, buildNotification(),
            if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0,
        )
        if (view == null) addWindow()
        _running.value = true
        return START_STICKY
    }

    override fun onDestroy() {
        view?.let {
            it.stopAnimating()
            runCatching { wm.removeView(it) }
        }
        view = null
        _running.value = false
        super.onDestroy()
    }

    private fun addWindow() {
        wm = getSystemService(WINDOW_SERVICE) as WindowManager
        val density = resources.displayMetrics.density
        val w = (176 * density).toInt()
        val h = (w * CatSceneRenderer.HEIGHT / CatSceneRenderer.WIDTH).toInt()

        @Suppress("DEPRECATION")
        val type = if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else WindowManager.LayoutParams.TYPE_PHONE
        params = WindowManager.LayoutParams(
            w, h, type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = 0
            y = (resources.displayMetrics.heightPixels * 0.62f).toInt()
        }

        val v = FloatingCatView(this, params, wm,
            onTap = {
                startActivity(
                    Intent(this, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                )
            },
            onLongPress = { stopSelf() },
        )
        wm.addView(v, params)
        v.startAnimating()
        view = v
    }

    private fun buildNotification(): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "떠다니는 고양이", NotificationManager.IMPORTANCE_MIN),
            )
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, FloatingCatService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("치즈가 화면 위를 돌아다니는 중 🐱")
            .setContentText("창을 길게 누르면 꺼져요")
            .setContentIntent(open)
            .addAction(0, "끄기", stop)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .build()
    }
}

/**
 * 장면을 매 프레임 그리고, 창 위치를 옮겨서 화면 위를 걸어다니게 하는 뷰.
 */
@SuppressLint("ViewConstructor")
private class FloatingCatView(
    context: Context,
    private val params: WindowManager.LayoutParams,
    private val wm: WindowManager,
    private val onTap: () -> Unit,
    private val onLongPress: () -> Unit,
) : View(context) {

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val border = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        color = Color.argb(90, 255, 255, 255)
    }
    private val startedAt = SystemClock.elapsedRealtime()
    private val density = resources.displayMetrics.density
    private val corner = 14 * density

    /** 걷는 속도(px/초)와 방향. */
    private val speed = 70 * density
    private var dir = 1
    private var baseY = params.y.toFloat()
    private var posX = params.x.toFloat()
    private var lastFrameNanos = 0L
    private var animating = false

    // 드래그 상태
    private var dragging = false
    private var downRawX = 0f
    private var downRawY = 0f
    private var downX = 0
    private var downY = 0
    private val touchSlop = ViewConfiguration.get(context).scaledTouchSlop
    private val longPress = Runnable {
        if (!dragging) {
            performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS)
            onLongPress()
        }
    }

    init {
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, corner)
            }
        }
        clipToOutline = true
        elevation = 8 * density
    }

    private val frameCallback = object : Choreographer.FrameCallback {
        override fun doFrame(frameTimeNanos: Long) {
            if (!animating) return
            val dt = if (lastFrameNanos == 0L) 0f else (frameTimeNanos - lastFrameNanos) / 1e9f
            lastFrameNanos = frameTimeNanos
            if (!dragging) walk(dt.coerceAtMost(0.1f))
            invalidate()
            Choreographer.getInstance().postFrameCallback(this)
        }
    }

    fun startAnimating() {
        if (animating) return
        animating = true
        lastFrameNanos = 0L
        Choreographer.getInstance().postFrameCallback(frameCallback)
    }

    fun stopAnimating() {
        animating = false
        Choreographer.getInstance().removeFrameCallback(frameCallback)
        removeCallbacks(longPress)
    }

    /** 가장자리 사이를 왔다갔다 하며 통통 튄다. */
    private fun walk(dt: Float) {
        val screenW = resources.displayMetrics.widthPixels
        val maxX = (screenW - params.width).coerceAtLeast(0).toFloat()
        posX += dir * speed * dt
        if (posX <= 0f) { posX = 0f; dir = 1 }
        if (posX >= maxX) { posX = maxX; dir = -1 }
        val t = (SystemClock.elapsedRealtime() - startedAt) / 1000f
        val hop = abs(sin(t * Math.PI.toFloat() * 2.2f)) * 6 * density
        params.x = posX.toInt()
        params.y = (baseY - hop).toInt()
        if (isAttachedToWindow) runCatching { wm.updateViewLayout(this, params) }
    }

    override fun onDraw(canvas: Canvas) {
        val s = width / CatSceneRenderer.WIDTH
        canvas.save()
        canvas.scale(s, s)
        CatSceneRenderer.drawScene(
            canvas, paint,
            elapsedMs = SystemClock.elapsedRealtime() - startedAt,
            confidence = 98,
            cameraLabel = "거실",
        )
        canvas.restore()
        border.strokeWidth = 2 * density
        canvas.drawRoundRect(1f, 1f, width - 1f, height - 1f, corner, corner, border)
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                dragging = false
                downRawX = event.rawX; downRawY = event.rawY
                downX = params.x; downY = params.y
                postDelayed(longPress, ViewConfiguration.getLongPressTimeout().toLong())
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = event.rawX - downRawX
                val dy = event.rawY - downRawY
                if (!dragging && (abs(dx) > touchSlop || abs(dy) > touchSlop)) {
                    dragging = true
                    removeCallbacks(longPress)
                }
                if (dragging) {
                    params.x = (downX + dx).toInt()
                    params.y = (downY + dy).toInt()
                    runCatching { wm.updateViewLayout(this, params) }
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                removeCallbacks(longPress)
                if (dragging) {
                    // 놓은 자리에서 다시 걸어다닌다.
                    posX = params.x.toFloat()
                    baseY = params.y.toFloat()
                    dragging = false
                } else if (event.actionMasked == MotionEvent.ACTION_UP &&
                    event.eventTime - event.downTime < ViewConfiguration.getLongPressTimeout()
                ) {
                    onTap()
                }
            }
        }
        return true
    }
}
