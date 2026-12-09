import AVFoundation
import WebRTC

/// 카메라 폰 쪽: 후면 카메라를 WebRTC 영상 트랙으로 만들고, 뷰어의 offer에 answer로 응답한다.
/// 보는 사람 여러 명(최대 3명)에게 같은 영상 트랙을 동시에 보낸다.
///
/// 말하기: 뷰어가 보낸 마이크 소리는 WebRTC가 받아서 바로 스피커로 튼다 (여러 명이면 섞어서).
/// 카메라는 소리를 보내지 않는다 → answer의 오디오는 받기 전용(recvonly).
/// 나중에 카메라 쪽 소리도 보내려면 RTC.configureAudio 주석 참고.
final class CameraStreamer {
    private let factory = RTC.factory
    private var capturer: RTCCameraVideoCapturer?
    private var source: RTCVideoSource?
    private(set) var track: RTCVideoTrack?
    /// 뷰어ID → 연결 (인원 제한은 AppStore.admit이 먼저 걸러준다).
    private var peers: [String: (pc: RTCPeerConnection, observer: PeerObserver)] = [:]
    private let lock = NSLock()
    private var capturing = false

    /// 뷰어별 연결 상태가 바뀔 때.
    var onPeerState: (String, RTCPeerConnectionState) -> Void = { _, _ in }

    func start(preview: RTCVideoRenderer) {
        guard track == nil else { return }
        let src = factory.videoSource()
        let t = factory.videoTrack(with: src, trackId: "cat_cam_video")
        t.add(preview)
        source = src
        track = t
        capturer = RTCCameraVideoCapturer(delegate: src)
        resumeCapture()
    }

    /// 화면이 보일 때 카메라를 켠다 (iOS도 백그라운드에선 카메라가 막힌다).
    func resumeCapture() {
        guard let capturer, !capturing else { return }
        let devices = RTCCameraVideoCapturer.captureDevices()
        guard let device = devices.first(where: { $0.position == .back }) ?? devices.first else { return }

        // 1280x720에 가장 가까운 포맷
        let formats = RTCCameraVideoCapturer.supportedFormats(for: device)
        let format = formats.min { a, b in
            Self.distance(a, to: (1280, 720)) < Self.distance(b, to: (1280, 720))
        }
        guard let format else { return }
        let maxFps = format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30
        capturer.startCapture(with: device, format: format, fps: Int(min(maxFps, 30)))
        capturing = true
    }

    func pauseCapture() {
        guard capturing else { return }
        capturer?.stopCapture()
        capturing = false
    }

    private func take(_ viewerId: String) -> RTCPeerConnection? {
        lock.lock(); defer { lock.unlock() }
        return peers.removeValue(forKey: viewerId)?.pc
    }

    private func current(_ viewerId: String) -> RTCPeerConnection? {
        lock.lock(); defer { lock.unlock() }
        return peers[viewerId]?.pc
    }

    /// 뷰어 [viewerId]의 offer SDP를 받아 answer SDP(ICE 후보 포함)를 돌려준다.
    /// 같은 뷰어가 다시 붙으면 그 뷰어의 예전 연결만 끊는다 (다른 뷰어는 그대로).
    func answer(viewerId: String, offerSdp: String) async throws -> String {
        guard let track else { throw NSError(domain: "CatCam", code: 1, userInfo: [NSLocalizedDescriptionKey: "camera not started"]) }
        take(viewerId)?.close()

        let waiter = GatheringWaiter()
        let obs = PeerObserver()
        obs.onGatheringComplete = { waiter.complete() }
        guard let pc = factory.peerConnection(with: RTC.config(), constraints: RTC.noConstraints, delegate: obs) else {
            throw NSError(domain: "CatCam", code: 2, userInfo: [NSLocalizedDescriptionKey: "peer connection failed"])
        }
        obs.onConnectionState = { [weak self, weak pc] state in
            // 이미 다른 연결로 바뀐 뷰어의 옛 연결 소식은 무시.
            guard let self, let pc, self.current(viewerId) === pc else { return }
            self.onPeerState(viewerId, state)
        }
        lock.lock(); peers[viewerId] = (pc, obs); lock.unlock()
        pc.add(track, streamIds: ["cat_cam"])

        try await pc.applyRemote(RTCSessionDescription(type: .offer, sdp: offerSdp))
        try await pc.applyLocal(try await pc.makeAnswer())
        await waiter.wait()
        return pc.localDescription?.sdp ?? ""
    }

    /// 뷰어별로 지금까지 받은 소리 패킷 수 (talkingViewers가 늘었는지 비교).
    private var audioPackets: [String: Int64] = [:]

    /// 지금 말하고 있는 보는 사람들 = 지난번 호출 뒤로 소리 패킷이 새로 들어온 뷰어ID. 0.4초마다 부른다.
    /// 보는 폰은 말하기 버튼을 누르는 동안만 소리를 보내서, 패킷이 들어온다 = 버튼을 누르고 있다.
    /// (소리 크기(audioLevel)는 스피커가 켜져 있어야 계산돼서, 스피커를 꺼 둔 상태에선 쓸 수 없다.)
    func talkingViewers() async -> Set<String> {
        lock.lock()
        let snapshot = peers.mapValues { $0.pc }
        lock.unlock()
        var result = Set<String>()
        var counts: [String: Int64] = [:]
        for (id, pc) in snapshot {
            let report: RTCStatisticsReport = await withCheckedContinuation { cont in
                pc.statistics { cont.resume(returning: $0) }
            }
            let packets = report.statistics.values
                .filter { $0.type == "inbound-rtp" && ($0.values["kind"] as? String) == "audio" }
                .compactMap { ($0.values["packetsReceived"] as? NSNumber)?.int64Value }
                .reduce(0, +)
            counts[id] = packets
            if packets > (audioPackets[id] ?? 0) { result.insert(id) }
        }
        audioPackets = counts
        return result
    }

    /// 뷰어 1명 연결 끊기 (내보내기).
    func disconnect(viewerId: String) {
        take(viewerId)?.close()
        onPeerState(viewerId, .closed)
    }

    /// 모든 뷰어 연결 끊기 ("새 QR").
    func disconnectAll() {
        lock.lock()
        let all = peers.values.map { $0.pc }
        peers.removeAll()
        lock.unlock()
        all.forEach { $0.close() }
    }

    func stop() {
        disconnectAll()
        pauseCapture()
        capturer = nil
        track = nil
        source = nil
    }

    private static func distance(_ f: AVCaptureDevice.Format, to target: (Int32, Int32)) -> Int32 {
        let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        return abs(d.width - target.0) + abs(d.height - target.1)
    }
}
