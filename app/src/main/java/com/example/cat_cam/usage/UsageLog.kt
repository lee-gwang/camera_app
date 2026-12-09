package com.example.cat_cam.usage

import android.content.Context
import android.os.SystemClock
import android.util.Log
import com.example.cat_cam.webrtc.CloudSignaling
import com.example.cat_cam.webrtc.LinkStats
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * 사용자별 하루 사용량 기록 (대시보드용).
 * - 사용자 = Firebase 익명 로그인 uid (앱 설치마다 하나)
 * - 문서: `usage/{uid}/days/{yyyy-MM-dd}` (기기 현지 날짜), merge + increment
 * - 뷰어 연결 1회가 끝날 때 쓰기 1번. 기록이 실패해도 시청에는 영향 없음 (로그만 남김).
 */
object UsageLog {
    private const val TAG = "UsageLog"

    /** 앱 시작 시: Firebase가 설정돼 있고 로그인 전이면 익명 로그인. */
    fun ensureSignedIn(context: Context) {
        if (!CloudSignaling.isAvailable(context)) return
        val auth = FirebaseAuth.getInstance()
        if (auth.currentUser != null) return
        auth.signInAnonymously().addOnFailureListener { Log.w(TAG, "anonymous sign-in failed", it) }
    }

    /** 뷰어의 연결 시도 1회. [onConnected] 후 [finish]하면 성공, 바로 [finish]하면 실패로 센다. */
    class Session(context: Context, private val cameraId: String) {
        private val enabled = CloudSignaling.isAvailable(context)
        private var connectedAt: Long? = null
        private var finished = false
        private var link: LinkStats? = null

        val isOpen: Boolean
            @Synchronized get() = !finished

        @Synchronized
        fun onConnected() {
            if (!finished && connectedAt == null) connectedAt = SystemClock.elapsedRealtime()
        }

        /** 연결 중 주기적으로: 마지막으로 본 경로·누적 수신 바이트. */
        @Synchronized
        fun updateLink(stats: LinkStats) {
            if (!finished) link = stats
        }

        /** 연결이 끝났을 때 (실패·끊김·사용자가 끊음·화면 닫힘). 여러 번 불러도 한 번만 기록. */
        @Synchronized
        fun finish() {
            if (finished) return
            finished = true
            if (!enabled) return
            val start = connectedAt
            val watchSeconds = if (start == null) 0L else (SystemClock.elapsedRealtime() - start) / 1000
            write(success = start != null, watchSeconds = watchSeconds, cameraId = cameraId, link = link)
        }
    }

    private fun write(success: Boolean, watchSeconds: Long, cameraId: String, link: LinkStats?) {
        val uid = FirebaseAuth.getInstance().currentUser?.uid ?: run {
            Log.w(TAG, "not signed in, skip usage")
            return
        }
        val now = Date()
        val day = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now)
        // Firestore 무료 한도는 미국 태평양 날짜 기준으로 초기화 → 대시보드가 그 날짜로 다시 묶을 수 있게.
        val quotaDay = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            .apply { timeZone = TimeZone.getTimeZone("America/Los_Angeles") }.format(now)
        val bytes = link?.bytesReceived ?: 0L
        val data = mutableMapOf<String, Any>(
            "connectAttempts" to FieldValue.increment(1),
            "connectSuccess" to FieldValue.increment(if (success) 1 else 0),
            "connectFail" to FieldValue.increment(if (success) 0 else 1),
            "watchSeconds" to FieldValue.increment(watchSeconds),
            "bytesReceived" to FieldValue.increment(bytes),
            "platform" to "android",
            "cameraIds" to FieldValue.arrayUnion(cameraId),
            "quotaAttempts" to mapOf(quotaDay to FieldValue.increment(1)),
        )
        // 경로별 연결 수 (routeDirect/routeStun/routeTurn), TURN이면 중계 바이트도 따로.
        link?.let {
            data["route" + it.route.replaceFirstChar(Char::uppercaseChar)] = FieldValue.increment(1)
            if (it.route == LinkStats.TURN) data["turnBytes"] = FieldValue.increment(bytes)
        }
        FirebaseFirestore.getInstance()
            .collection("usage").document(uid).collection("days").document(day)
            .set(data, SetOptions.merge())
            .addOnFailureListener { Log.w(TAG, "usage write failed", it) }
    }
}
