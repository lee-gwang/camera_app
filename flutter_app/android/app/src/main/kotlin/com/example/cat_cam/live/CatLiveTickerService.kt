package com.example.cat_cam.live

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.IBinder
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.glance.appwidget.updateAll
import com.example.cat_cam.data.CatStatusStore
import com.example.cat_cam.ui.CatSceneRenderer
import com.example.cat_cam.widget.CatCamWidget
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * 고양이가 감지된 동안, 위젯·잠금화면 알림을 0.8초 간격으로 "다음 포즈" 프레임으로 바꿔서
 * 배민라이더 아이콘처럼 움직이는 것처럼 보이게 하는 포그라운드 서비스.
 *
 * 위젯(RemoteViews)과 알림은 OS 구조상 CSS 같은 연속 애니메이션이 불가능하고, 이미지를
 * 계속 다시 밀어넣는(updateAll / notify) 방식으로만 "움직이는 것처럼" 보이게 할 수 있다.
 * Android는 화면이 꺼지거나 앱이 백그라운드로 가면 일반 타이머를 죽이기 때문에, 지속 알림에
 * 묶인 포그라운드 서비스로 돌려야 안 죽고 계속 틱이 돈다 — 그 대가로 감지 중인 동안은
 * 계속 배터리/CPU를 쓴다 (틱마다 320x160 비트맵 1장 렌더 + 위젯/알림 갱신).
 */
class CatLiveTickerService : Service() {
    private var job: Job? = null
    private val scope = CoroutineScope(Dispatchers.Default + SupervisorJob())

    companion object {
        private const val TICK_MS = 800L

        fun start(context: Context) {
            ContextCompat.startForegroundService(context, Intent(context, CatLiveTickerService::class.java))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, CatLiveTickerService::class.java))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val status = CatStatusStore.load(applicationContext)
        if (!status.detected || !CatLiveUpdateNotifier.canShow(applicationContext, status)) {
            stopSelf()
            return START_NOT_STICKY
        }

        startForeground(CatLiveUpdateNotifier.NOTIFICATION_ID, CatLiveUpdateNotifier.buildNotification(applicationContext, status))

        if (job?.isActive != true) {
            val startedAt = SystemClock.elapsedRealtime()
            job = scope.launch {
                while (isActive) {
                    val current = CatStatusStore.load(applicationContext)
                    if (!current.isViewerMode || !current.detected || !current.liveUpdateEnabled) {
                        stopSelf()
                        return@launch
                    }
                    val elapsed = SystemClock.elapsedRealtime() - startedAt
                    CatSceneRenderer.ensurePartsLoaded(applicationContext)
                    val frame = CatSceneRenderer.renderCatFrame(
                        elapsedMs = elapsed,
                        confidence = current.confidence,
                        cameraLabel = current.cameraName,
                        mode = CatSceneRenderer.modeOf(CatStatusStore.resolvedAnimMode(current)),
                        skin = current.catSkin,
                        breed = current.catBreed,
                    )
                    CatStatusStore.snapshotFile(applicationContext).outputStream().use {
                        frame.compress(Bitmap.CompressFormat.JPEG, 85, it)
                    }
                    CatCamWidget().updateAll(applicationContext)
                    CatLiveUpdateNotifier.update(applicationContext, current)
                    delay(TICK_MS)
                }
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        job?.cancel()
        scope.cancel()
        super.onDestroy()
    }
}
