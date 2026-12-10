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
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.example.cat_cam.MainActivity
import com.example.cat_cam.R
import com.example.cat_cam.data.CatStatusStore
import com.example.cat_cam.ui.CatSceneRenderer
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlin.math.abs

/**
 * 다른 앱 위에 배경 없이 치즈 고양이와 놀이기구만 깔끔하게 띄워 두는 오버레이 서비스.
 *
 * - 화면 여기저기 돌아다니지 않고 놓아둔 한자리에 고정되어 제자리 모션(꼬리·앞발·장난감)만 움직인다.
 * - 손가락으로 끌어서 원하는 위치로 옮기면 그 자리에 그대로 머문다.
 * - 탭: 앱 열기 / 길게 누르기: 끄기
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
        val st = CatStatusStore.load(applicationContext)
        if (!st.isViewerMode) {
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
        val dm = resources.displayMetrics
        val density = dm.density
        val w = (156 * density).toInt()
        val h = (w * CatSceneRenderer.OVERLAY_HEIGHT / CatSceneRenderer.OVERLAY_WIDTH).toInt()

        @Suppress("DEPRECATION")
        val type = if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else WindowManager.LayoutParams.TYPE_PHONE
        params = WindowManager.LayoutParams(
            w, h, type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = (dm.widthPixels - w - (16 * density).toInt()).coerceAtLeast(0)
            y = (dm.heightPixels * 0.66f).toInt()
        }

        val v = FloatingCatView(
            this, params, wm,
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
                NotificationChannel(CHANNEL_ID, "떠다니는 치즈", NotificationManager.IMPORTANCE_MIN),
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
            .setSmallIcon(R.drawable.ic_stat_cat)
            .setContentTitle("치즈가 화면 위에 떠 있어요")
            .setContentText("끌어서 위치를 옮기거나 길게 눌러 끌 수 있어요")
            .setContentIntent(open)
            .addAction(0, "끄기", stop)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .build()
    }
}

/**
 * 완전 투명한 배경 위에 고양이와 놀이기구만 제자리에서 그리는 뷰 (자동 이동 없음).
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
    private val startedAt = SystemClock.elapsedRealtime()
    private var animating = false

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
        setBackgroundColor(Color.TRANSPARENT)
    }

    private val frameCallback = object : Choreographer.FrameCallback {
        override fun doFrame(frameTimeNanos: Long) {
            if (!animating) return
            invalidate()
            Choreographer.getInstance().postFrameCallback(this)
        }
    }

    fun startAnimating() {
        if (animating) return
        animating = true
        Choreographer.getInstance().postFrameCallback(frameCallback)
    }

    fun stopAnimating() {
        animating = false
        Choreographer.getInstance().removeFrameCallback(frameCallback)
        removeCallbacks(longPress)
    }

    override fun onDraw(canvas: Canvas) {
        CatSceneRenderer.ensurePartsLoaded(context)
        val st = CatStatusStore.state.value
        if (!st.isViewerMode) {
            FloatingCatService.stop(context)
            return
        }
        val s = width / CatSceneRenderer.OVERLAY_WIDTH
        val mode = CatSceneRenderer.modeOf(CatStatusStore.resolvedAnimMode(st))
        canvas.save()
        canvas.scale(s, s)
        CatSceneRenderer.drawCharacterOnly(
            canvas,
            paint,
            elapsedMs = SystemClock.elapsedRealtime() - startedAt,
            mode = mode,
            skin = st.catSkin,
            breed = st.catBreed,
        )
        canvas.restore()
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                dragging = false
                downRawX = event.rawX
                downRawY = event.rawY
                downX = params.x
                downY = params.y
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
                    val maxX = (resources.displayMetrics.widthPixels - params.width).coerceAtLeast(0)
                    val maxY = (resources.displayMetrics.heightPixels - params.height).coerceAtLeast(0)
                    params.x = (downX + dx).toInt().coerceIn(0, maxX)
                    params.y = (downY + dy).toInt().coerceIn(0, maxY)
                    runCatching { wm.updateViewLayout(this, params) }
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                removeCallbacks(longPress)
                if (dragging) {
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
