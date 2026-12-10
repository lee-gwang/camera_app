package com.example.cat_cam.live

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.example.cat_cam.MainActivity
import com.example.cat_cam.R
import com.example.cat_cam.data.CatStatus
import com.example.cat_cam.data.CatStatusStore
import com.example.cat_cam.data.clockText
import com.example.cat_cam.data.durationText
import com.example.cat_cam.data.relativeTimeText

/**
 * iOS Live Activity에 해당하는 안드로이드 쪽 표현: Android 16+ "Live Updates"(승격된 지속 알림).
 * 승격되면 잠금화면 맨 위에 탭 없이 펼쳐진 채로 뜨고, 상태 표시줄에 칩도 생긴다.
 *
 * 승격 조건: 표준/BigText/Progress/Call 스타일만, colorized 금지, 커스텀 뷰(RemoteViews) 금지.
 * 그래서 목업 카드를 통째로 그릴 수는 없고, 시스템 템플릿(제목/본문/큰 이미지/칩)만 쓴다.
 * 커스텀 뷰를 넣으면 승격이 빠지고 잠금화면에서 접힌 일반 알림으로 떨어진다.
 *
 * 큰 이미지는 [CatLiveTickerService]가 0.8초마다 덮어쓰는 현재 포즈 프레임이라, 잠금화면에서
 * 고양이가 움직이는 것처럼 보인다.
 */
object CatLiveUpdateNotifier {
    private const val CHANNEL_ID = "cat_live"
    const val NOTIFICATION_ID = 1001

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        // Live Updates로 승격되려면 IMPORTANCE_MIN이 아니어야 한다.
        val channel = NotificationChannel(CHANNEL_ID, "고양이 실시간 상태", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "냥캠이 고양이를 감지하면 잠금화면에 실시간으로 보여줘요."
            setShowBadge(false)
            setSound(null, null)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        nm.createNotificationChannel(channel)
    }

    /** 알림 권한이 있고 Live Update가 켜져 있고 보는 폰 모드일 때만 알림을 띄울 수 있다. */
    fun canShow(context: Context, status: CatStatus): Boolean {
        if (!status.isViewerMode) return false
        if (!status.liveUpdateEnabled) return false
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) return false
        return true
    }

    /**
     * 알림 객체만 만들고 올리지는 않는다 ([CatLiveTickerService]가 startForeground(id, notification)에
     * 쓰기 위해 분리). 호출 전 [canShow]로 먼저 조건을 확인할 것.
     */
    fun buildNotification(context: Context, status: CatStatus): Notification {
        ensureChannel(context)

        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val title = if (status.detected) "치즈가 ${status.activity.ifBlank { "${status.cameraName}에 있어요" }}" else "치즈 자리 비움"
        val body = if (status.detected) {
            "냥캠 · ${status.cameraName} · ${clockText(status.detectedSinceMillis)}부터 ${durationText(status.detectedSinceMillis)} · 고양이 ${status.confidence}%"
        } else {
            "마지막 목격 ${relativeTimeText(status.lastSeenMillis)} · CAM 01 ${status.cameraName} 감시 중"
        }

        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_cat)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .setRequestPromotedOngoing(true)
            .setShortCriticalText(if (status.detected) "LIVE 치즈" else "대기")

        if (status.detected && status.detectedSinceMillis > 0) {
            builder.setWhen(status.detectedSinceMillis).setUsesChronometer(true).setShowWhen(true)
        }

        // 틱마다 CatLiveTickerService가 덮어쓰는 현재 포즈 프레임 → 잠금화면에서 움직이는 이미지.
        CatStatusStore.loadSnapshot(context, maxSide = 256)?.let { builder.setLargeIcon(it) }

        return builder.build()
    }

    fun cancel(context: Context) {
        NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
    }

    fun update(context: Context, status: CatStatus) {
        val nm = NotificationManagerCompat.from(context)
        if (!status.isViewerMode || !status.liveUpdateEnabled) {
            nm.cancel(NOTIFICATION_ID)
            return
        }
        if (!canShow(context, status)) return

        try {
            nm.notify(NOTIFICATION_ID, buildNotification(context, status))
        } catch (_: SecurityException) {
            // 알림 권한이 회수된 경우: 조용히 무시
        }
    }

    /** Android 16+에서 사용자가 이 앱의 Live Updates를 꺼뒀는지 확인. */
    fun canPostPromoted(context: Context): Boolean =
        NotificationManagerCompat.from(context).canPostPromotedNotifications()
}
