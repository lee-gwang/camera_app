package com.example.cat_cam.webrtc

import android.content.Context
import android.media.AudioAttributes
import kotlinx.coroutines.suspendCancellableCoroutine
import org.webrtc.DataChannel
import org.webrtc.DefaultVideoDecoderFactory
import org.webrtc.DefaultVideoEncoderFactory
import org.webrtc.EglBase
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.audio.JavaAudioDeviceModule
import java.net.Inet4Address
import java.net.NetworkInterface
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** 카메라·뷰어가 같이 쓰는 WebRTC 공용 객체. 앱 프로세스당 하나. */
object Rtc {
    /** 같은 와이파이에서 카메라 폰이 신호(offer/answer)를 받는 포트. */
    const val SIGNALING_PORT = 8787

    val egl: EglBase by lazy { EglBase.create() }

    @Volatile private var factory: PeerConnectionFactory? = null

    fun factory(context: Context): PeerConnectionFactory = factory ?: synchronized(this) {
        factory ?: run {
            PeerConnectionFactory.initialize(
                PeerConnectionFactory.InitializationOptions.builder(context.applicationContext)
                    .createInitializationOptions(),
            )
            PeerConnectionFactory.builder()
                .setAudioDeviceModule(audioDevice(context.applicationContext))
                .setVideoEncoderFactory(DefaultVideoEncoderFactory(egl.eglBaseContext, true, true))
                .setVideoDecoderFactory(DefaultVideoDecoderFactory(egl.eglBaseContext))
                .createPeerConnectionFactory()
                .also { factory = it }
        }
    }

    /**
     * 마이크·스피커.
     * - 마이크(뷰어 "누르고 말하기"): 폰의 하드웨어 에코·잡음 제거를 켜고, WebRTC 자체 처리
     *   (잡음 제거·에코 제거·자동 음량)도 기본으로 같이 돈다.
     * - 스피커(카메라 폰): 통화용 수화기가 아니라 미디어 스피커로 크게 나오게 USAGE_MEDIA.
     *   볼륨은 카메라 폰의 미디어 볼륨을 따른다.
     *
     * 나중에 카메라 쪽 소리도 보내게 되면 (양쪽 통화): 카메라 폰이 스피커로 틀면서 동시에 녹음하게 되니
     * 에코 제거가 중요해진다. 그땐 USAGE_VOICE_COMMUNICATION + 스피커폰(AudioManager.setCommunicationDevice)으로
     * 바꾸는 게 하드웨어 에코 제거가 더 잘 듣는다. 카메라 폰 쪽 마이크 트랙은 CameraStreamer.answer에서 추가.
     */
    private fun audioDevice(context: Context) = JavaAudioDeviceModule.builder(context)
        .setUseHardwareAcousticEchoCanceler(true)
        .setUseHardwareNoiseSuppressor(true)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build(),
        )
        .createAudioDeviceModule()

    /** 공개 STUN: 밖에서도 공인 IP 후보를 만들어 직접(P2P) 연결을 시도한다. Cloudflare 기본, 구글 예비. */
    private val STUN_URLS = listOf("stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302")

    /**
     * TURN 서버 자리 (나중에 따로 테스트). 직접 연결이 안 되는 망(일부 LTE·회사 와이파이)에서 중계용.
     * 예: PeerConnection.IceServer.builder("turn:turn.example.com:3478")
     *         .setUsername("...").setPassword("...").createIceServer()
     */
    private val turnServers: List<PeerConnection.IceServer> = emptyList()

    fun config() = PeerConnection.RTCConfiguration(
        STUN_URLS.map { PeerConnection.IceServer.builder(it).createIceServer() } + turnServers,
    ).apply {
        sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
    }

    /** 이 폰의 기기 이름 (예: "Samsung SM-S921N"). 카메라 폰의 보는 사람 목록에 보인다. */
    fun deviceName(): String {
        val maker = android.os.Build.MANUFACTURER.orEmpty().replaceFirstChar { it.uppercase() }
        val model = android.os.Build.MODEL.orEmpty()
        val name = if (model.startsWith(maker, ignoreCase = true)) model else "$maker $model"
        return name.trim().take(40)
    }

    /** 와이파이 내부 IPv4 주소 (예: 192.168.0.12). 뷰어가 이 주소로 접속한다. */
    fun localIpv4(): String? = NetworkInterface.getNetworkInterfaces().toList()
        .filter { it.isUp && !it.isLoopback }
        .sortedByDescending { it.name.startsWith("wlan") }
        .flatMap { it.inetAddresses.toList() }
        .filterIsInstance<Inet4Address>()
        .firstOrNull { it.isSiteLocalAddress }
        ?.hostAddress
}

/** 필요한 콜백만 오버라이드해서 쓰려고 만든 빈 Observer. */
open class PcObserver : PeerConnection.Observer {
    override fun onSignalingChange(state: PeerConnection.SignalingState?) {}
    override fun onIceConnectionChange(state: PeerConnection.IceConnectionState?) {}
    override fun onIceConnectionReceivingChange(receiving: Boolean) {}
    override fun onIceGatheringChange(state: PeerConnection.IceGatheringState?) {}
    override fun onIceCandidate(candidate: IceCandidate?) {}
    override fun onIceCandidatesRemoved(candidates: Array<out IceCandidate>?) {}
    override fun onAddStream(stream: MediaStream?) {}
    override fun onRemoveStream(stream: MediaStream?) {}
    override fun onDataChannel(channel: DataChannel?) {}
    override fun onRenegotiationNeeded() {}
}

private open class BaseSdpObserver : SdpObserver {
    override fun onCreateSuccess(sdp: SessionDescription?) {}
    override fun onSetSuccess() {}
    override fun onCreateFailure(error: String?) {}
    override fun onSetFailure(error: String?) {}
}

suspend fun PeerConnection.createOfferAwait(): SessionDescription = createSdp(offer = true)
suspend fun PeerConnection.createAnswerAwait(): SessionDescription = createSdp(offer = false)

private suspend fun PeerConnection.createSdp(offer: Boolean): SessionDescription =
    suspendCancellableCoroutine { cont ->
        val observer = object : BaseSdpObserver() {
            override fun onCreateSuccess(sdp: SessionDescription?) { cont.resume(sdp!!) }
            override fun onCreateFailure(error: String?) { cont.resumeWithException(IllegalStateException(error)) }
        }
        if (offer) createOffer(observer, MediaConstraints()) else createAnswer(observer, MediaConstraints())
    }

suspend fun PeerConnection.setLocalAwait(sdp: SessionDescription) = setSdp(sdp, local = true)
suspend fun PeerConnection.setRemoteAwait(sdp: SessionDescription) = setSdp(sdp, local = false)

private suspend fun PeerConnection.setSdp(sdp: SessionDescription, local: Boolean): Unit =
    suspendCancellableCoroutine { cont ->
        val observer = object : BaseSdpObserver() {
            override fun onSetSuccess() { cont.resume(Unit) }
            override fun onSetFailure(error: String?) { cont.resumeWithException(IllegalStateException(error)) }
        }
        if (local) setLocalDescription(observer, sdp) else setRemoteDescription(observer, sdp)
    }
