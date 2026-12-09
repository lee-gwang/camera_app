package com.example.cat_cam.webrtc

import android.content.Context
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume
import org.webrtc.Camera2Enumerator
import org.webrtc.CameraVideoCapturer
import org.webrtc.PeerConnection
import org.webrtc.SessionDescription
import org.webrtc.SurfaceTextureHelper
import org.webrtc.VideoSink
import org.webrtc.VideoSource
import org.webrtc.VideoTrack

/**
 * 카메라 폰 쪽: 후면 카메라를 WebRTC 영상 트랙으로 만들고, 뷰어가 offer를 보내면 그 뷰어에게 영상을 보낸다.
 * 보는 사람 여러 명(최대 3명)에게 같은 영상 트랙을 동시에 보낸다.
 *
 * 말하기: 뷰어가 보낸 마이크 소리는 따로 할 일 없이 WebRTC가 받아서 바로 스피커로 튼다
 * (Rtc.audioDevice, 미디어 볼륨). 여러 명이 동시에 말하면 WebRTC가 섞어서 튼다.
 * 카메라는 소리를 보내지 않는다 → 응답(answer)의 오디오는 받기 전용(recvonly)이 된다.
 * 나중에 카메라 쪽 소리도 보내려면: factory.createAudioTrack을 만들어 여기서 pc.addTrack (영상 트랙처럼),
 * 뷰어 쪽 트랜시버를 SEND_RECV로 바꾸고, 카메라 폰에 마이크 권한·에코 제거 설정 (Rtc.audioDevice 주석).
 */
class CameraStreamer(context: Context) {
    private val appContext = context.applicationContext
    private val factory = Rtc.factory(appContext)

    private var capturer: CameraVideoCapturer? = null
    private var textureHelper: SurfaceTextureHelper? = null
    private var source: VideoSource? = null
    private var track: VideoTrack? = null
    /** 뷰어ID → 연결 (최대 3명, 인원 제한은 PairingStore.admit이 먼저 걸러준다). */
    private val peers = HashMap<String, PeerConnection>()

    /** 뷰어별 연결 상태가 바뀔 때 (예: CONNECTED, DISCONNECTED). */
    var onPeerState: (viewerId: String, PeerConnection.PeerConnectionState) -> Unit = { _, _ -> }

    fun startCapture(localPreview: VideoSink) {
        if (track != null) return
        val enumerator = Camera2Enumerator(appContext)
        val name = enumerator.deviceNames.firstOrNull { enumerator.isBackFacing(it) }
            ?: enumerator.deviceNames.first()
        val cap = enumerator.createCapturer(name, null)
        val helper = SurfaceTextureHelper.create("CameraCapture", Rtc.egl.eglBaseContext)
        val src = factory.createVideoSource(false)
        cap.initialize(helper, appContext, src.capturerObserver)
        val t = factory.createVideoTrack("cat_cam_video", src)
        t.addSink(localPreview)

        capturer = cap; textureHelper = helper; source = src; track = t
        resumeCapture()
    }

    private var capturing = false

    /**
     * 화면이 보일 때 카메라를 켠다. 잠금화면·백그라운드에서는 OS가 카메라를 막기 때문에
     * (5단계 포그라운드 서비스 전까지는) 화면이 다시 보일 때마다 다시 켜야 한다.
     */
    fun resumeCapture() {
        val cap = capturer ?: return
        if (capturing) return
        cap.startCapture(1280, 720, 30)
        capturing = true
    }

    fun pauseCapture() {
        if (!capturing) return
        runCatching { capturer?.stopCapture() }
        capturing = false
    }

    /**
     * 뷰어 [viewerId]의 offer SDP를 받아 answer SDP(ICE 후보 포함)를 돌려준다.
     * 같은 뷰어가 다시 붙으면 그 뷰어의 예전 연결만 끊는다 (다른 뷰어는 그대로).
     */
    suspend fun answer(viewerId: String, offerSdp: String): String {
        val videoTrack = checkNotNull(track) { "camera not started" }
        synchronized(peers) { peers.remove(viewerId) }?.close()

        val gathered = CompletableDeferred<Unit>()
        var self: PeerConnection? = null
        val pc = checkNotNull(
            factory.createPeerConnection(Rtc.config(), object : PcObserver() {
                override fun onIceGatheringChange(state: PeerConnection.IceGatheringState?) {
                    if (state == PeerConnection.IceGatheringState.COMPLETE) gathered.complete(Unit)
                }
                override fun onConnectionChange(newState: PeerConnection.PeerConnectionState?) {
                    val state = newState ?: return
                    // 이미 다른 연결로 바뀐 뷰어의 옛 연결 소식은 무시.
                    if (self == null || synchronized(peers) { peers[viewerId] } !== self) return
                    onPeerState(viewerId, state)
                }
            }),
        )
        self = pc
        synchronized(peers) { peers[viewerId] = pc }
        pc.addTrack(videoTrack, listOf("cat_cam"))

        pc.setRemoteAwait(SessionDescription(SessionDescription.Type.OFFER, offerSdp))
        pc.setLocalAwait(pc.createAnswerAwait())
        withTimeoutOrNull(3_000) { gathered.await() }
        return pc.localDescription.description
    }

    /**
     * 지금 말하고 있는 보는 사람들 (받는 소리 크기가 [threshold]보다 큰 뷰어ID).
     * 화면의 "○○님이 말하는 중" 표시용. 0.5초쯤마다 불러서 쓴다.
     */
    suspend fun talkingViewers(threshold: Double = 0.02): Set<String> {
        val snapshot = synchronized(peers) { peers.toMap() }
        return snapshot.filter { (_, pc) -> (receivedAudioLevel(pc) ?: 0.0) > threshold }.keys
    }

    /** 받은 오디오 크기 0.0~1.0 (stats inbound-rtp audioLevel). */
    private suspend fun receivedAudioLevel(pc: PeerConnection): Double? = withTimeoutOrNull(1_000) {
        suspendCancellableCoroutine { cont ->
            pc.getStats { report ->
                val level = report.statsMap.values
                    .filter { it.type == "inbound-rtp" && it.members["kind"] == "audio" }
                    .mapNotNull { (it.members["audioLevel"] as? Number)?.toDouble() }
                    .maxOrNull()
                if (cont.isActive) cont.resume(level)
            }
        }
    }

    /** 뷰어 1명 연결 끊기 (내보내기). */
    fun disconnect(viewerId: String) {
        synchronized(peers) { peers.remove(viewerId) }?.close()
        onPeerState(viewerId, PeerConnection.PeerConnectionState.CLOSED)
    }

    /** 모든 뷰어 연결 끊기 ("새 QR"). */
    fun disconnectAll() {
        synchronized(peers) { peers.values.toList().also { peers.clear() } }.forEach { it.close() }
    }

    fun stop() {
        synchronized(peers) { peers.values.toList().also { peers.clear() } }.forEach { it.close() }
        pauseCapture()
        capturer?.dispose(); capturer = null
        track?.dispose(); track = null
        source?.dispose(); source = null
        textureHelper?.dispose(); textureHelper = null
    }
}
