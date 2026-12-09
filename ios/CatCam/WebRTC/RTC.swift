import AVFoundation
import Foundation
import WebRTC

/// 카메라·뷰어가 같이 쓰는 WebRTC 공용 객체 (안드로이드 Rtc.kt와 같은 역할).
enum RTC {
    /// 같은 와이파이에서 카메라 폰이 offer를 받는 포트 (docs/PROTOCOL.md).
    static let signalingPort: UInt16 = 8787

    static let factory: RTCPeerConnectionFactory = {
        RTCInitializeSSL()
        configureAudio()
        return RTCPeerConnectionFactory(
            encoderFactory: RTCDefaultVideoEncoderFactory(),
            decoderFactory: RTCDefaultVideoDecoderFactory()
        )
    }()

    // MARK: 소리 (뷰어 "누르고 말하기" → 카메라 폰 스피커)

    /// 말하기가 끝나 WebRTC가 오디오를 내려놓았을 때 (SilentKeepAlive가 무음 재생을 다시 켠다).
    static let audioReleased = Notification.Name("catcam.audioReleased")
    /// WebRTC가 지금 오디오(마이크·스피커)를 쓰는 중인지. 이 동안엔 SilentKeepAlive가 오디오 설정을 건드리지 않는다.
    @MainActor static private(set) var audioInUse = false

    /// WebRTC 오디오는 수동(useManualAudio)으로 켠다: 평소엔 꺼 두고
    /// 뷰어는 버튼을 누르는 동안만, 카메라는 촬영 중에만 켠다 → 평소엔 마이크 사용 표시(주황 점)도 안 뜬다.
    /// - playAndRecord + voiceChat: 아이폰 음성 처리(에코·잡음 제거, 자동 음량)가 켜진다. WebRTC 자체 잡음 제거도 같이 돈다.
    /// - defaultToSpeaker: 수화기가 아니라 아래 스피커로 크게.
    /// - mixWithOthers: 잠금화면 애니메이션용 무음 재생(SilentKeepAlive)·다른 앱 소리를 끊지 않는다.
    ///
    /// 나중에 카메라 쪽 소리도 보내게 되면 (양쪽 통화): 카메라 폰은 스피커로 틀면서 동시에 녹음하게 되니
    /// voiceChat 모드의 에코 제거가 꼭 필요하다 (지금 설정 그대로 두면 된다). 카메라 마이크 트랙은
    /// CameraStreamer.answer에서 영상 트랙처럼 pc.add로 붙이고, 뷰어 쪽 오디오 트랜시버를 sendRecv로 바꾼다.
    private static func configureAudio() {
        let config = RTCAudioSessionConfiguration.webRTC()
        config.category = AVAudioSession.Category.playAndRecord.rawValue
        config.mode = AVAudioSession.Mode.voiceChat.rawValue
        config.categoryOptions = [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP]
        RTCAudioSessionConfiguration.setWebRTC(config)
        let session = RTCAudioSession.sharedInstance()
        session.useManualAudio = true
        session.isAudioEnabled = false
    }

    /// WebRTC 오디오 켜기/끄기. 끌 때는 잠시 뒤 [audioReleased]를 알린다 (WebRTC가 오디오를 다 내려놓은 뒤).
    @MainActor static func setAudio(_ on: Bool) {
        _ = factory
        guard audioInUse != on else { return }
        audioInUse = on
        RTCAudioSession.sharedInstance().isAudioEnabled = on
        if !on {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 600_000_000)
                if !audioInUse { NotificationCenter.default.post(name: audioReleased, object: nil) }
            }
        }
    }

    /// 이 폰의 기기 이름 (예: "iPhone15,2" = iPhone 14 Pro). 카메라 폰의 보는 사람 목록에 보인다.
    static let deviceName: String = {
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        return machine.isEmpty ? "iPhone" : machine
    }()

    /// 마이크 권한 (처음 한 번 팝업). 결과는 메인 스레드로.
    static func requestMic(_ done: @escaping @MainActor (Bool) -> Void) {
        AVAudioSession.sharedInstance().requestRecordPermission { ok in
            Task { @MainActor in done(ok) }
        }
    }

    static var micGranted: Bool {
        AVAudioSession.sharedInstance().recordPermission == .granted
    }

    /// 공개 STUN: 밖에서도 공인 IP 후보를 만들어 직접(P2P) 연결을 시도한다. Cloudflare 기본, 구글 예비.
    private static let stunServers = [
        RTCIceServer(urlStrings: ["stun:stun.cloudflare.com:3478"]),
        RTCIceServer(urlStrings: ["stun:stun.l.google.com:19302"]),
    ]

    /// TURN 서버 자리 (나중에 따로 테스트). 직접 연결이 안 되는 망에서 중계용.
    /// 예: RTCIceServer(urlStrings: ["turn:turn.example.com:3478"], username: "...", credential: "...")
    private static let turnServers: [RTCIceServer] = []

    static func config() -> RTCConfiguration {
        let c = RTCConfiguration()
        c.sdpSemantics = .unifiedPlan
        c.iceServers = stunServers + turnServers
        return c
    }

    static let noConstraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)

    /// 와이파이(en0) IPv4 주소. 뷰어가 이 주소로 접속한다.
    static func localIPv4() -> String? {
        var result: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: ifa.ifa_name)
            guard name == "en0" else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                result = String(cString: host)
            }
        }
        return result
    }
}

/// 필요한 콜백만 클로저로 받는 PeerConnection delegate.
final class PeerObserver: NSObject, RTCPeerConnectionDelegate {
    var onGatheringComplete: () -> Void = {}
    var onConnectionState: (RTCPeerConnectionState) -> Void = { _ in }
    var onVideoTrack: (RTCVideoTrack) -> Void = { _ in }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {
        if newState == .complete { onGatheringComplete() }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
        onConnectionState(newState)
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd rtpReceiver: RTCRtpReceiver,
                        streams mediaStreams: [RTCMediaStream]) {
        if let track = rtpReceiver.track as? RTCVideoTrack { onVideoTrack(track) }
    }
}

enum RTCAsyncError: Error { case noSdp }

/// 콜백 API를 async로 감싼 것들.
extension RTCPeerConnection {
    func makeOffer() async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { cont in
            offer(for: RTC.noConstraints) { sdp, error in
                if let sdp { cont.resume(returning: sdp) } else { cont.resume(throwing: error ?? RTCAsyncError.noSdp) }
            }
        }
    }

    func makeAnswer() async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { cont in
            answer(for: RTC.noConstraints) { sdp, error in
                if let sdp { cont.resume(returning: sdp) } else { cont.resume(throwing: error ?? RTCAsyncError.noSdp) }
            }
        }
    }

    func applyLocal(_ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            setLocalDescription(sdp) { error in
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            }
        }
    }

    func applyRemote(_ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            setRemoteDescription(sdp) { error in
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            }
        }
    }
}

/// ICE 후보 수집이 끝날 때까지 (최대 timeout초) 기다린다 — non-trickle이라 SDP에 후보를 다 담기 위해.
final class GatheringWaiter {
    private var continuation: CheckedContinuation<Void, Never>?
    private var done = false
    private let lock = NSLock()

    func complete() {
        lock.lock(); defer { lock.unlock() }
        done = true
        continuation?.resume()
        continuation = nil
    }

    func wait(timeout: TimeInterval = 3) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            lock.lock()
            if done { lock.unlock(); cont.resume(); return }
            continuation = cont
            lock.unlock()
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in self?.complete() }
        }
    }
}
