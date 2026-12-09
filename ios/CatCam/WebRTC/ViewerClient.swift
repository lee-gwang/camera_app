import Foundation
import WebRTC

enum ViewerError: LocalizedError {
    case unauthorized(String)
    case http(Int, String)

    var errorDescription: String? {
        switch self {
        case .unauthorized(let msg): return msg
        case .http(let code, let body): return body.isEmpty ? "카메라 응답 오류 \(code)" : body
        }
    }
}

/// 연결 경로 + 받은 바이트 수.
struct LinkStats {
    static let direct = "direct"
    static let stun = "stun"
    static let turn = "turn"

    let route: String
    let bytesReceived: Int64
}

/// 뷰어 폰 쪽: 카메라 폰에 offer를 보내고, 받은 영상 트랙을 [onVideoTrack]으로 넘긴다.
/// Firebase가 설정돼 있으면 Firestore(외부망)로, 아니면 같은 와이파이로 카메라 IP에 직접 보낸다.
final class ViewerClient {
    private let factory = RTC.factory
    private var peer: RTCPeerConnection?
    private var observer: PeerObserver?
    private var micTrack: RTCAudioTrack?

    /// 카메라에 연결한다. viewerId·viewerName으로 카메라가 보는 사람을 구분한다 (최대 3명).
    /// 카메라가 알려준 지금 카메라 이름을 돌려준다 (모르면 nil).
    @discardableResult
    func connect(
        camera: PairInfo,
        viewerId: String,
        viewerName: String,
        onVideoTrack: @escaping (RTCVideoTrack) -> Void,
        onState: @escaping (RTCPeerConnectionState) -> Void
    ) async throws -> String? {
        close()
        let waiter = GatheringWaiter()
        let obs = PeerObserver()
        obs.onGatheringComplete = { waiter.complete() }
        obs.onVideoTrack = onVideoTrack
        obs.onConnectionState = onState
        guard let pc = factory.peerConnection(with: RTC.config(), constraints: RTC.noConstraints, delegate: obs) else {
            throw ViewerError.http(0, "peer connection failed")
        }
        peer = pc
        observer = obs

        // 영상은 받기만.
        let initDir = RTCRtpTransceiverInit()
        initDir.direction = .recvOnly
        pc.addTransceiver(of: .video, init: initDir)
        // 말하기용 마이크는 보내기만 ("누르고 말하기"). 실제 녹음은 버튼을 누르는 동안만 켠다 (RTC.setAudio).
        // 마이크 권한이 이미 있을 때만 붙인다 → 연결만 해서는 마이크 권한 팝업이 뜨지 않는다.
        // 권한이 없으면 처음 말하기 버튼을 누를 때 권한을 묻고, 허용하면 마이크를 붙여 다시 연결한다.
        if RTC.micGranted {
            let mic = factory.audioTrack(with: factory.audioSource(with: RTC.noConstraints), trackId: "cat_cam_mic")
            mic.isEnabled = false
            micTrack = mic
            let micInit = RTCRtpTransceiverInit()
            micInit.direction = .sendOnly
            micInit.streamIds = ["cat_cam"]
            pc.addTransceiver(with: mic, init: micInit)
        }

        try await pc.applyLocal(try await pc.makeOffer())
        await waiter.wait()
        let offer = pc.localDescription?.sdp ?? ""
        let result: ExchangeResult
        if CloudSignaling.isAvailable {
            result = try await CloudSignaling.exchange(camera, viewerId: viewerId, viewerName: viewerName, offer: offer,
                                                   device: RTC.deviceName)
        } else {
            guard !camera.host.isEmpty else { throw ViewerError.http(0, "카메라 IP가 없어요. Firebase 설정이 필요해요.") }
            result = try await postOffer(host: camera.host, key: camera.key, viewerId: viewerId, viewerName: viewerName, offer: offer)
        }
        try await pc.applyRemote(RTCSessionDescription(type: .answer, sdp: result.answer))
        return result.cameraName
    }

    /// 이 연결에 마이크가 붙어 있는지 (권한을 받은 뒤 연결했는지).
    var hasMic: Bool { micTrack != nil }

    /// "누르고 말하기": 누르는 동안 true. 마이크 권한은 화면에서 먼저 받는다.
    @MainActor func setTalking(_ on: Bool) {
        guard peer != nil else { return }
        micTrack?.isEnabled = on
        RTC.setAudio(on)
    }

    func close() {
        micTrack?.isEnabled = false
        if micTrack != nil { Task { @MainActor in RTC.setAudio(false) } }
        micTrack = nil
        peer?.close()
        peer = nil
        observer = nil
    }

    /// 지금 쓰고 있는 연결 경로와 지금까지 받은 바이트 (사용량 기록용). 연결 전이면 nil.
    /// 경로: 양쪽 후보 중 relay가 있으면 turn, srflx/prflx가 있으면 stun, 둘 다 host면 direct.
    func linkStats() async -> LinkStats? {
        guard let pc = peer else { return nil }
        let report: RTCStatisticsReport = await withCheckedContinuation { cont in
            pc.statistics { cont.resume(returning: $0) }
        }
        let stats = report.statistics
        let pairId = stats.values.first { $0.type == "transport" }?.values["selectedCandidatePairId"] as? String
        let pair = pairId.flatMap { stats[$0] } ?? stats.values.first {
            $0.type == "candidate-pair"
                && ($0.values["state"] as? String) == "succeeded"
                && ($0.values["nominated"] as? NSNumber)?.boolValue == true
        }
        guard let pair else { return nil }
        let types = ["localCandidateId", "remoteCandidateId"].compactMap { key -> String? in
            guard let id = pair.values[key] as? String else { return nil }
            return stats[id]?.values["candidateType"] as? String
        }
        let route: String
        if types.contains("relay") {
            route = LinkStats.turn
        } else if types.contains("srflx") || types.contains("prflx") {
            route = LinkStats.stun
        } else {
            route = LinkStats.direct
        }
        let bytes = (pair.values["bytesReceived"] as? NSNumber)?.int64Value ?? 0
        return LinkStats(route: route, bytesReceived: bytes)
    }

    private func postOffer(host: String, key: String, viewerId: String, viewerName: String, offer: String) async throws -> ExchangeResult {
        guard let url = URL(string: "http://\(host):\(RTC.signalingPort)/offer") else {
            throw ViewerError.http(0, "잘못된 카메라 주소: \(host)")
        }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "X-CatCam-Key")
        req.setValue(viewerId, forHTTPHeaderField: "X-CatCam-Viewer")
        req.setValue(LanSignalingServer.formEncode(viewerName), forHTTPHeaderField: "X-CatCam-Name")
        req.setValue(LanSignalingServer.formEncode(RTC.deviceName), forHTTPHeaderField: "X-CatCam-Device")
        req.httpBody = offer.data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        let body = String(data: data, encoding: .utf8) ?? ""
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        let http = response as? HTTPURLResponse
        if code == 401 { throw ViewerError.unauthorized(body) }
        if code == 403 { throw ViewerRejectedError(code: http?.value(forHTTPHeaderField: "X-CatCam-Error") ?? RejectCode.full) }
        guard code == 200 else { throw ViewerError.http(code, body) }
        let name = http?.value(forHTTPHeaderField: "X-CatCam-Camera-Name").map(LanSignalingServer.formDecode)
        return ExchangeResult(answer: body, cameraName: name)
    }
}
