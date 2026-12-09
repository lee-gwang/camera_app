package com.example.cat_cam.webrtc

import android.content.Context
import android.util.Log
import com.example.cat_cam.pairing.PairInfo
import com.google.firebase.FirebaseApp
import com.google.firebase.firestore.DocumentReference
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.ListenerRegistration
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import java.security.MessageDigest
import java.util.UUID
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * 외부망 시그널링 (4단계): Firebase Firestore로 offer/answer를 주고받는다.
 * 규칙은 docs/PROTOCOL.md "4. 외부망 시그널링".
 *
 * - 방 문서: `rooms/{sha256("<카메라ID>:<비밀키>") 소문자 hex}` → 비밀키를 아는 뷰어만 방을 찾을 수 있다.
 *   "새 QR"로 키를 바꾸면 방도 바뀌어서 예전 뷰어는 더 못 들어온다.
 * - 보는 사람마다 `rooms/{방}/viewers/{뷰어ID}` 문서 하나를 쓴다 (최대 3명이 동시에 볼 수 있다).
 * - 카메라는 viewers 컬렉션을 구독하고 있다가 새 offer가 오면 answer(또는 거절 사유)를 써 준다.
 * - ICE 후보는 LAN 때처럼 SDP 안에 다 넣는다(non-trickle). STUN 공인 IP 후보도 SDP에 같이 들어간다.
 */
object CloudSignaling {
    private const val TAG = "CloudSignaling"
    private const val COLLECTION = "rooms"
    private const val VIEWERS = "viewers"

    /** 뷰어가 answer를 기다리는 최대 시간. */
    private const val ANSWER_TIMEOUT_MS = 20_000L

    /** 이보다 오래된 offer는 카메라가 무시한다 (카메라가 꺼져 있을 때 쌓인 것). */
    private const val OFFER_MAX_AGE_MS = 60_000L

    /** google-services.json을 넣고 빌드했는지 (없으면 LAN만 쓴다). */
    fun isAvailable(context: Context): Boolean =
        FirebaseApp.getApps(context.applicationContext).isNotEmpty()

    fun roomId(info: PairInfo): String =
        MessageDigest.getInstance("SHA-256")
            .digest("${info.id}:${info.key}".toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }

    private fun room(info: PairInfo): DocumentReference =
        FirebaseFirestore.getInstance().collection(COLLECTION).document(roomId(info))

    /** 뷰어마다 따로 쓰는 자리: `rooms/{방}/viewers/{뷰어ID}` (여러 명이 동시에 봐도 안 섞인다). */
    private fun viewerDoc(info: PairInfo, viewerId: String): DocumentReference =
        room(info).collection(VIEWERS).document(viewerId)

    // ---- 카메라 쪽 ----

    /**
     * 방의 뷰어 자리들을 구독하고, 새 offer가 오면 [onOffer]로 answer(또는 거절)를 만들어 써 준다.
     * 돌려준 [ListenerRegistration]을 remove()하면 멈춘다 (키를 바꾸면 새로 시작해야 한다).
     */
    fun listenAsCamera(
        info: PairInfo,
        scope: CoroutineScope,
        onOffer: suspend (ViewerOffer) -> CameraReply,
    ): ListenerRegistration {
        val handled = HashMap<String, String>() // 뷰어ID → 마지막으로 처리한 offerId
        // Firestore 구독은 오류(예: 규칙 게시 전 권한 거부)가 한 번 나면 그대로 멈춘다.
        // 카메라는 계속 켜 두는 기기라서 10초 뒤 다시 구독한다 (앱을 껐다 켜지 않아도 되게).
        var current: ListenerRegistration? = null
        var stopped = false
        val main = android.os.Handler(android.os.Looper.getMainLooper())
        lateinit var subscribe: () -> Unit
        subscribe = { current = room(info).collection(VIEWERS).addSnapshotListener { snap, error ->
            if (error != null) {
                Log.w(TAG, "listen failed, retry in 10s", error)
                current?.remove()
                main.postDelayed({ if (!stopped) subscribe() }, LISTEN_RETRY_MS)
                return@addSnapshotListener
            }
            if (snap == null) return@addSnapshotListener
            for (doc in snap.documents) {
                if (doc.metadata.hasPendingWrites()) continue
                val viewerId = doc.id
                val offerId = doc.getString("offerId") ?: continue
                val offer = doc.getString("offer") ?: continue
                val at = doc.getLong("at") ?: 0L
                if (handled[viewerId] == offerId || doc.getString("answerFor") == offerId) continue
                if (System.currentTimeMillis() - at > OFFER_MAX_AGE_MS) continue
                handled[viewerId] = offerId
                val name = doc.getString("name").orEmpty()
                val device = doc.getString("device").orEmpty()
                scope.launch {
                    runCatching {
                        val fields = when (val reply = onOffer(ViewerOffer(viewerId, name, offer, device))) {
                            is CameraReply.Answer -> mapOf(
                                "answer" to reply.sdp, "answerFor" to offerId, "cameraName" to reply.cameraName,
                            )
                            is CameraReply.Rejected -> mapOf("error" to reply.code, "answerFor" to offerId)
                        }
                        doc.reference.update(fields).await()
                    }.onFailure { Log.w(TAG, "answer failed", it) }
                }
            }
        } }
        subscribe()
        return ListenerRegistration {
            stopped = true
            main.removeCallbacksAndMessages(null)
            current?.remove()
        }
    }

    private const val LISTEN_RETRY_MS = 10_000L

    // ---- 뷰어 쪽 ----

    /**
     * 내 자리에 offer를 쓰고 카메라의 answer를 기다린다.
     * 카메라가 꺼져 있으면 [CameraOfflineException], 거절하면 [ViewerRejectedException].
     */
    suspend fun exchange(
        info: PairInfo,
        viewerId: String,
        viewerName: String,
        offer: String,
        device: String = "",
    ): ExchangeResult {
        val doc = viewerDoc(info, viewerId)
        val offerId = UUID.randomUUID().toString()
        val answer = CompletableDeferred<ExchangeResult>()
        val reg = doc.addSnapshotListener { snap, error ->
            if (error != null) { answer.completeExceptionally(error); return@addSnapshotListener }
            if (snap?.getString("answerFor") != offerId) return@addSnapshotListener
            val rejected = snap.getString("error")
            if (rejected != null) {
                answer.completeExceptionally(ViewerRejectedException(rejected))
            } else {
                snap.getString("answer")?.let { answer.complete(ExchangeResult(it, snap.getString("cameraName"))) }
            }
        }
        try {
            // set = 문서를 통째로 덮어써서 예전 answer/error를 지운다.
            val fields = mapOf(
                "name" to viewerName, "offer" to offer, "offerId" to offerId,
                "at" to System.currentTimeMillis(),
            )
            try {
                doc.set(fields + ("device" to device)).await()
            } catch (e: FirebaseFirestoreException) {
                // 콘솔 규칙이 아직 device 필드를 모르면 (게시 전) 기기 이름 없이 다시 쓴다.
                if (e.code != FirebaseFirestoreException.Code.PERMISSION_DENIED) throw e
                doc.set(fields).await()
            }
            return withTimeoutOrNull(ANSWER_TIMEOUT_MS) { answer.await() }
                ?: throw CameraOfflineException()
        } finally {
            reg.remove()
        }
    }
}

class CameraOfflineException : Exception("카메라가 응답이 없어요. 카메라 폰에서 냥캠 앱이 켜져 있는지 확인해 주세요.")

private suspend fun <T> com.google.android.gms.tasks.Task<T>.await(): T =
    suspendCancellableCoroutine { cont ->
        addOnSuccessListener { cont.resume(it) }
        addOnFailureListener { cont.resumeWithException(it) }
        addOnCanceledListener { cont.cancel() }
    }
