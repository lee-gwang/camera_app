package com.example.cat_cam.webrtc

import android.content.Context
import com.example.cat_cam.pairing.PairInfo
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume
import org.webrtc.AudioSource
import org.webrtc.AudioTrack
import org.webrtc.MediaConstraints
import org.webrtc.MediaStreamTrack
import org.webrtc.PeerConnection
import org.webrtc.RtpTransceiver
import org.webrtc.SessionDescription
import org.webrtc.VideoSink
import org.webrtc.VideoTrack
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLDecoder
import java.net.URLEncoder

/** 연결 경로 + 받은 바이트 수. */
data class LinkStats(val route: String, val bytesReceived: Long) {
    companion object {
        const val DIRECT = "direct"
        const val STUN = "stun"
        const val TURN = "turn"
    }
}

/**
 * 뷰어 폰 쪽: 카메라 폰에 offer를 보내고, 받은 영상을 [sink]에 그린다.
 * Firebase가 설정돼 있으면 Firestore(외부망)로, 아니면 같은 와이파이로 카메라 IP에 직접 보낸다.
 */
class ViewerClient(context: Context) {
    private val appContext = context.applicationContext
    private val factory = Rtc.factory(appContext)
    private var peer: PeerConnection? = null
    private var micSource: AudioSource? = null
    private var micTrack: AudioTrack? = null

    /**
     * 카메라에 연결한다. [viewerId]·[viewerName]으로 카메라가 보는 사람을 구분한다 (최대 3명).
     * 카메라가 알려준 지금 카메라 이름을 돌려준다 (모르면 null).
     */
    suspend fun connect(
        camera: PairInfo,
        viewerId: String,
        viewerName: String,
        sink: VideoSink,
        onState: (PeerConnection.PeerConnectionState) -> Unit,
    ): String? {
        close()
        val gathered = CompletableDeferred<Unit>()
        val pc = checkNotNull(
            factory.createPeerConnection(Rtc.config(), object : PcObserver() {
                override fun onIceGatheringChange(state: PeerConnection.IceGatheringState?) {
                    if (state == PeerConnection.IceGatheringState.COMPLETE) gathered.complete(Unit)
                }
                override fun onTrack(transceiver: RtpTransceiver?) {
                    (transceiver?.receiver?.track() as? VideoTrack)?.addSink(sink)
                }
                override fun onConnectionChange(newState: PeerConnection.PeerConnectionState?) {
                    newState?.let(onState)
                }
            }),
        )
        peer = pc
        // 영상은 받기만.
        pc.addTransceiver(
            MediaStreamTrack.MediaType.MEDIA_TYPE_VIDEO,
            RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.RECV_ONLY),
        )
        // 말하기용 마이크는 보내기만 ("누르고 말하기"). 연결은 처음부터 만들어 두고,
        // 실제 녹음은 버튼을 누르는 동안만 켠다 → 평소엔 마이크 사용 표시(초록 점)도 안 뜬다.
        // 마이크 권한이 아직 없어도 연결은 되고, 권한을 받은 뒤 누르면 그때부터 녹음된다.
        pc.setAudioRecording(false)
        val source = factory.createAudioSource(MediaConstraints())
        val track = factory.createAudioTrack("cat_cam_mic", source).apply { setEnabled(false) }
        micSource = source
        micTrack = track
        pc.addTransceiver(
            track,
            RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.SEND_ONLY, listOf("cat_cam")),
        )

        pc.setLocalAwait(pc.createOfferAwait())
        withTimeoutOrNull(3_000) { gathered.await() }
        val offer = pc.localDescription.description
        val result = if (CloudSignaling.isAvailable(appContext)) {
            CloudSignaling.exchange(camera, viewerId, viewerName, offer, Rtc.deviceName())
        } else {
            check(camera.host.isNotBlank()) { "카메라 IP가 없어요. Firebase 설정이 필요해요." }
            postOffer(camera.host, camera.key, viewerId, viewerName, offer)
        }
        pc.setRemoteAwait(SessionDescription(SessionDescription.Type.ANSWER, result.answer))
        return result.cameraName
    }

    /** "누르고 말하기": 누르는 동안 true. 마이크 권한(RECORD_AUDIO)은 화면에서 먼저 받는다. */
    fun setTalking(on: Boolean) {
        val pc = peer ?: return
        micTrack?.setEnabled(on)
        pc.setAudioRecording(on)
    }

    fun close() {
        peer?.setAudioRecording(false)
        peer?.close()
        peer = null
        micTrack?.dispose(); micTrack = null
        micSource?.dispose(); micSource = null
    }

    /**
     * 지금 쓰고 있는 연결 경로와 지금까지 받은 바이트 (사용량 기록용). 연결 전이면 null.
     * 경로: 양쪽 후보 중 relay가 있으면 turn, srflx/prflx가 있으면 stun, 둘 다 host면 direct.
     */
    suspend fun linkStats(): LinkStats? {
        val pc = peer ?: return null
        val report = suspendCancellableCoroutine { cont ->
            pc.getStats { cont.resume(it) }
        }
        val stats = report.statsMap
        val pairId = stats.values.firstOrNull { it.type == "transport" }
            ?.members?.get("selectedCandidatePairId") as? String
        val pair = pairId?.let { stats[it] }
            ?: stats.values.firstOrNull {
                it.type == "candidate-pair" && it.members["state"] == "succeeded" && it.members["nominated"] == true
            }
            ?: return null
        val types = listOf("localCandidateId", "remoteCandidateId").mapNotNull { key ->
            (pair.members[key] as? String)?.let { stats[it]?.members?.get("candidateType") as? String }
        }
        val route = when {
            "relay" in types -> LinkStats.TURN
            "srflx" in types || "prflx" in types -> LinkStats.STUN
            else -> LinkStats.DIRECT
        }
        val bytes = (pair.members["bytesReceived"] as? Number)?.toLong() ?: 0L
        return LinkStats(route, bytes)
    }

    private suspend fun postOffer(
        host: String,
        key: String,
        viewerId: String,
        viewerName: String,
        offer: String,
    ): ExchangeResult = withContext(Dispatchers.IO) {
        val conn = URL("http://$host:${Rtc.SIGNALING_PORT}/offer").openConnection() as HttpURLConnection
        try {
            conn.requestMethod = "POST"
            conn.doOutput = true
            conn.connectTimeout = 5_000
            conn.readTimeout = 10_000
            conn.setRequestProperty("Content-Type", "text/plain; charset=utf-8")
            conn.setRequestProperty("X-CatCam-Key", key)
            conn.setRequestProperty("X-CatCam-Viewer", viewerId)
            conn.setRequestProperty("X-CatCam-Name", URLEncoder.encode(viewerName, "UTF-8"))
            conn.setRequestProperty("X-CatCam-Device", URLEncoder.encode(Rtc.deviceName(), "UTF-8"))
            conn.outputStream.use { it.write(offer.toByteArray(Charsets.UTF_8)) }
            val body = (if (conn.responseCode in 200..299) conn.inputStream else conn.errorStream)
                ?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (conn.responseCode == 401) throw SecurityException(body)
            if (conn.responseCode == 403) {
                throw ViewerRejectedException(conn.getHeaderField("X-CatCam-Error") ?: RejectCode.FULL)
            }
            check(conn.responseCode == 200) { body.ifBlank { "카메라 응답 오류 ${conn.responseCode}" } }
            val name = conn.getHeaderField("X-CatCam-Camera-Name")
                ?.let { runCatching { URLDecoder.decode(it, "UTF-8") }.getOrNull() }
            ExchangeResult(body, name)
        } finally {
            conn.disconnect()
        }
    }
}
