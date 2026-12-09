import AVFoundation
import FirebaseFirestore
import SwiftUI
import WebRTC

/// 카메라 화면의 상태 + WebRTC/서버 수명 관리.
@MainActor
final class CameraModeModel: ObservableObject {
    /// 뷰어ID → 연결 상태 (보는 사람 목록에 "보는 중" 표시).
    @Published var viewerStates: [String: RTCPeerConnectionState] = [:]
    @Published var showQr = true
    @Published var showViewers = false
    @Published var qrVersion = 0
    /// 지금 말하고 있는 보는 사람 ID ("○○님이 말하는 중").
    @Published var talkers: [String] = []
    private var talkTask: Task<Void, Never>?
    let ip = RTC.localIPv4()
    /// Firebase가 있으면 외부망(Firestore), 없으면 같은 와이파이(LAN) 시그널링.
    let cloud = CloudSignaling.isAvailable
    let renderer = RTCMTLVideoView()

    private let streamer = CameraStreamer()
    private var server: LanSignalingServer?
    private var cloudListener: ListenerRegistration?
    private var started = false

    /// QR에 넣을 주소. 외부망 모드면 비워 둔다 (카메라 ID·비밀키로 방을 찾는다).
    var qrHost: String? { cloud ? "" : ip }

    var watching: Int { viewerStates.values.filter { $0 == .connected }.count }

    /// 뷰어 연결 요청 처리: 보는 사람 3명 제한·내보낸 사람 확인 후 answer.
    private func makeHandler() -> (ViewerOffer) async throws -> CameraReply {
        let streamer = self.streamer
        return { offer in
            let (admission, name) = await MainActor.run {
                (AppStore.shared.admit(viewerId: offer.viewerId, name: offer.viewerName, device: offer.device),
                 AppStore.shared.cameraName)
            }
            switch admission {
            case .full: return .rejected(code: RejectCode.full)
            case .removed: return .rejected(code: RejectCode.removed)
            case .ok:
                let sdp = try await streamer.answer(viewerId: offer.viewerId, offerSdp: offer.sdp)
                return .answer(sdp: sdp, cameraName: name)
            }
        }
    }

    /// 지금 비밀키로 Firestore 방을 (다시) 구독한다. "새 QR"로 키가 바뀌면 다시 불러야 한다.
    func listenCloud(_ info: PairInfo) {
        cloudListener?.remove()
        cloudListener = CloudSignaling.listenAsCamera(info, onOffer: makeHandler())
    }

    func start(info: PairInfo) {
        guard !started else { return }
        started = true
        streamer.onPeerState = { [weak self] id, state in
            Task { @MainActor in
                guard let self else { return }
                self.viewerStates[id] = state
                // 처음 누가 붙으면 QR을 자동으로 숨긴다 (가족 초대는 "연동 QR"로 다시 띄운다).
                if state == .connected { self.showQr = false }
            }
        }
        // 카메라 권한을 받은 뒤에 캡처 시작 (처음엔 권한 팝업이 뜬다).
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            Task { @MainActor in
                guard let self, granted else { return }
                self.streamer.start(preview: self.renderer)
            }
        }
        startTalkWatch()
        if cloud {
            listenCloud(info)
        } else {
            let s = LanSignalingServer(authorize: { AppStore.isValidKey($0) }, onOffer: makeHandler())
            s.start()
            server = s
        }
    }

    /// "새 QR": 모든 뷰어 연결을 끊는다.
    func resetViewers() {
        streamer.disconnectAll()
        viewerStates = [:]
    }

    func remove(_ viewerId: String) {
        streamer.disconnect(viewerId: viewerId)
        AppStore.shared.removeMember(viewerId)
    }

    /// 보는 사람이 말하기 버튼을 누르면 그 사람 쪽 소리 패킷이 들어오기 시작한다 (안 누르면 안 온다).
    /// 0.4초마다 확인해서 누가 말하는지 표시하고, 말하는 사람이 있을 때만 이 폰 오디오(스피커)를 켠다.
    /// 아이폰은 스피커만 써도 음성 처리 때문에 마이크 권한이 필요해서, 권한 팝업은 처음 누가 말할 때 뜬다
    /// (카메라를 켜거나 연결만 해서는 뜨지 않는다. 이 폰 소리를 보내지는 않는다).
    /// 말이 끊겨도 표시는 1.2초, 스피커는 5초 유지 (깜빡임·끊김 방지).
    private func startTalkWatch() {
        talkTask?.cancel()
        let streamer = self.streamer
        talkTask = Task { [weak self] in
            var lastHeard: [String: Date] = [:]
            while !Task.isCancelled {
                let now = Date()
                if self?.watching ?? 0 > 0 {
                    for id in await streamer.talkingViewers() { lastHeard[id] = now }
                }
                let speakerOn = lastHeard.values.contains { now.timeIntervalSince($0) < 5 }
                RTC.setAudio(speakerOn)
                let list = lastHeard.filter { now.timeIntervalSince($0.value) < 1.2 }.keys.sorted()
                lastHeard = lastHeard.filter { now.timeIntervalSince($0.value) < 5 }
                if self?.talkers != list { self?.talkers = list }
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
        }
    }

    var talkText: String? {
        guard !talkers.isEmpty else { return nil }
        let members = AppStore.shared.members
        let names = talkers.map { id in members.first { $0.id == id }?.name ?? AppStore.defaultViewerName }
        return "🔊 " + names.joined(separator: "님, ") + "님이 말하는 중"
    }

    func stop() {
        talkTask?.cancel(); talkTask = nil
        talkers = []
        RTC.setAudio(false)
        server?.stop(); server = nil
        cloudListener?.remove(); cloudListener = nil
        streamer.stop()
        started = false
    }

    func setActive(_ active: Bool) {
        if active { streamer.resumeCapture() } else { streamer.pauseCapture() }
    }

    /// 지금 보고 있는 사람 이름 (연결된 사람만).
    var viewerText: String {
        let members = AppStore.shared.members
        let names = viewerStates.filter { $0.value == .connected }.keys
            .map { id in members.first { $0.id == id }?.name ?? AppStore.defaultViewerName }
            .sorted()
        if !names.isEmpty { return "👀 보는 중: " + names.joined(separator: ", ") }
        if viewerStates.values.contains(where: { $0 == .connecting || $0 == .new }) { return "연결 중…" }
        return "지금 보는 사람 없음"
    }
}

/// 공기계(카메라 역할) 화면. 후면 카메라를 WebRTC로 내보내고 연동 QR을 띄운다.
struct CameraModeView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = CameraModeModel()
    @State private var renaming = false
    @State private var nameDraft = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoView(renderer: model.renderer).ignoresSafeArea()

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        pill("● \(store.cameraName)", Color.red.opacity(0.8))
                        if model.qrHost == nil { pill("와이파이에 연결해 주세요", .black.opacity(0.6)) }
                        pill(model.viewerText, .black.opacity(0.6))
                        if let t = model.talkText { pill(t, Color.green.opacity(0.8)) }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 8) {
                        if !model.showQr {
                            Button("연동 QR") { model.showQr = true; model.showViewers = false }
                                .buttonStyle(.borderedProminent)
                        }
                        // 지금 실제로 보고 있는 사람 수 (등록된 사람 수는 눌러서 들어간 목록에서).
                        Button("보는 사람 \(model.watching)/\(AppStore.maxViewers)") {
                            model.showViewers.toggle(); model.showQr = false
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                Spacer()
                HStack {
                    Spacer()
                    Button("역할 바꾸기") { store.role = .unset }
                        .buttonStyle(.bordered).tint(.white)
                    Spacer()
                }
            }
            .padding()

            if model.showQr, let host = model.qrHost {
                PairingQrCard(
                    info: store.cameraInfo(host: host),
                    version: model.qrVersion,
                    memberCount: store.members.count,
                    onRename: { nameDraft = store.cameraName; renaming = true },
                    onReset: {
                        model.resetViewers()
                        store.resetCameraKey()
                        model.qrVersion += 1
                        if model.cloud { model.listenCloud(store.cameraInfo(host: "")) }
                    },
                    onClose: { model.showQr = false }
                )
            } else if model.showViewers {
                ViewersCard(
                    members: store.members,
                    states: model.viewerStates,
                    onRemove: { model.remove($0) },
                    onClose: { model.showViewers = false }
                )
            }
        }
        .alert("카메라 이름", isPresented: $renaming) {
            TextField("예: 거실", text: $nameDraft)
            Button("저장") { store.setCameraName(nameDraft) }
            Button("취소", role: .cancel) {}
        }
        // CCTV는 화면이 계속 켜져 있어야 한다.
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            model.start(info: store.cameraInfo(host: ""))
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            model.stop()
        }
        .onChange(of: scenePhase) { phase in
            model.setActive(phase == .active)
        }
    }

    private func pill(_ text: String, _ bg: Color) -> some View {
        Text(text)
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(bg, in: Capsule())
    }
}

/// 뷰어 폰으로 찍을 연동 QR (카메라 ID·비밀키·IP·카메라 이름이 들어 있다). 가족 3명까지 같은 QR을 찍는다.
private struct PairingQrCard: View {
    let info: PairInfo
    let version: Int
    let memberCount: Int
    let onRename: () -> Void
    let onReset: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text("보는 폰으로 QR을 찍어주세요").font(.headline).foregroundStyle(.black)
            Text("가족 \(AppStore.maxViewers)명까지 같은 QR을 찍으면 돼요 (지금 \(memberCount)명)")
                .font(.caption).foregroundStyle(.gray)
            if let image = QR.image(for: info.uri) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 240, height: 240)
            }
            HStack {
                Text("📷 \(info.name)").font(.subheadline.bold()).foregroundStyle(.black)
                Button("이름 바꾸기", action: onRename).font(.subheadline)
            }
            HStack {
                Button("새 QR (모두 연동 해제)", action: onReset)
                Button("닫기", action: onClose)
            }
            .font(.subheadline)
        }
        .padding(20)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        .padding(24)
        .id("\(version)-\(info.name)")
    }
}

/// 이 카메라를 보는 사람 목록 (최대 3명). 내보내면 "새 QR" 전까지 다시 못 들어온다.
private struct ViewersCard: View {
    let members: [ViewerMember]
    let states: [String: RTCPeerConnectionState]
    let onRemove: (String) -> Void
    let onClose: () -> Void
    @State private var confirm: ViewerMember?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("등록된 사람 \(members.count)/\(AppStore.maxViewers)").font(.headline).foregroundStyle(.black)
            Text("지금 보는 중 \(members.filter { states[$0.id] == .connected }.count)명")
                .font(.caption).foregroundStyle(.gray)
            if members.isEmpty {
                Text("아직 아무도 등록하지 않았어요. '연동 QR'을 보여주세요.").font(.subheadline).foregroundStyle(.gray)
            }
            ForEach(members) { m in
                let watching = states[m.id] == .connected
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("👤 \(m.name)").font(.body.weight(.semibold)).foregroundStyle(.black)
                        Text("📱 " + ((m.device?.isEmpty == false) ? m.device! : "기기 정보 없음 (앱 업데이트 전 등록)"))
                            .font(.caption).foregroundStyle(.gray)
                        Text(watching ? "● 지금 보는 중" : "○ 안 보는 중")
                            .font(.caption).foregroundStyle(watching ? .green : .gray)
                    }
                    Spacer()
                    Button("등록 해제", role: .destructive) { confirm = m }
                }
            }
            HStack {
                Spacer()
                Button("닫기", action: onClose)
            }
        }
        .padding(20)
        .frame(maxWidth: 360)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        .padding(24)
        .alert(
            "'\(confirm?.name ?? "")' 등록을 해제할까요?",
            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })
        ) {
            Button("해제", role: .destructive) {
                if let m = confirm { onRemove(m.id) }
                confirm = nil
            }
            Button("취소", role: .cancel) { confirm = nil }
        } message: {
            Text(((confirm?.device).map { "기기: \($0)\n" } ?? "") +
                 "지금 보고 있으면 바로 끊겨요. 이 기기가 다시 보려면 '새 QR'을 만들어 다시 찍어야 해요.")
        }
    }
}
