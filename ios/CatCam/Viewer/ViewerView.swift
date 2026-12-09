import SwiftUI
import WebRTC

/// 뷰어 화면 상태: 연동된 카메라에 자동 연결해서 영상을 보여준다.
@MainActor
final class ViewerModel: ObservableObject {
    @Published var status = "연결 안 됨"
    @Published var connected = false
    @Published var talking = false
    let renderer = RTCMTLVideoView()
    private let client = ViewerClient()
    private var currentTrack: RTCVideoTrack?
    /// 지금 연결 시도의 사용량 기록 (끝날 때 Firestore에 1번 쓴다).
    private var usage: UsageLog.Session?
    /// 진행 중인 연결 시도 (끊을 때 아직 연결 중이면 같이 취소).
    private var connectTask: Task<Void, Never>?
    /// 백그라운드로 가면서 끊은 카메라 (앱으로 돌아오면 다시 연결).
    private var resumeCamera: PairInfo?

    /// 지금 연결(시도) 중인 카메라 — 마이크 권한을 받은 뒤 다시 연결할 때 쓴다.
    private var currentCamera: PairInfo?

    /// 이 연결에 마이크가 붙어 있는지.
    var hasMic: Bool { client.hasMic }

    /// 마이크 권한을 방금 받았을 때: 마이크를 붙여서 다시 연결.
    func reconnectWithMic() {
        guard let camera = currentCamera else { return }
        connect(to: camera)
    }

    func connect(to camera: PairInfo) {
        currentCamera = camera
        status = "연결 중…"
        setTalking(false)
        connected = false
        connectTask?.cancel()
        usage?.finish()
        let session = UsageLog.Session(cameraId: camera.id)
        usage = session
        connectTask = Task {
            do {
                try await connectClient(camera, session: session)
            } catch {
                session.finish()
                // 직접 끊은 경우 (홈으로 나감 등)는 오류 문구를 띄우지 않는다.
                if !Task.isCancelled { status = Self.message(for: error) }
            }
        }
    }

    /// 홈으로 나가거나 화면이 꺼지면 바로 끊고, 앱으로 돌아오면 다시 연결.
    func scenePhaseChanged(_ phase: ScenePhase, camera: PairInfo?) {
        switch phase {
        case .background:
            guard let camera else { return }
            resumeCamera = camera
            disconnect()
        case .active:
            guard let camera = resumeCamera else { return }
            resumeCamera = nil
            connect(to: camera)
        default:
            break
        }
    }

    private func connectClient(_ camera: PairInfo, session: UsageLog.Session) async throws {
        let client = self.client
        let store = AppStore.shared
        let name = try await client.connect(
            camera: camera,
            viewerId: store.viewerId,
            viewerName: store.myName,
            onVideoTrack: { [weak self] track in
                Task { @MainActor in
                    guard let self else { return }
                    self.currentTrack?.remove(self.renderer)
                    track.add(self.renderer)
                    self.currentTrack = track
                }
            },
            onState: { [weak self] state in
                switch state {
                case .connected:
                    session.onConnected()
                    // 연결 경로·수신량을 10초마다 갱신 (끝날 때 마지막 값이 기록된다).
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        while session.isOpen {
                            if let stats = await client.linkStats() { session.updateLink(stats) }
                            try? await Task.sleep(nanoseconds: 10_000_000_000)
                        }
                    }
                case .failed, .closed: session.finish()
                default: break
                }
                Task { @MainActor in
                    self?.status = Self.text(for: state)
                    self?.connected = state == .connected
                    if state != .connected { self?.setTalking(false) }
                }
            }
        )
        if let name { store.updateCameraName(camera.id, name: name) }
    }

    private static func message(for error: Error) -> String {
        switch error {
        case ViewerError.unauthorized(let msg):
            return "🔒 \(msg)"
        case let rejected as ViewerRejectedError:
            return "🚫 " + (rejected.errorDescription ?? "")
        case CloudSignalingError.cameraOffline:
            return (CloudSignalingError.cameraOffline.errorDescription ?? "") +
                " (카메라에서 '새 QR'을 눌렀다면 QR을 다시 찍어주세요)"
        default:
            if CloudSignaling.isAvailable {
                return "인터넷 연결을 확인해 주세요. (\(error.localizedDescription))"
            }
            return "카메라를 못 찾았어요. 같은 와이파이인지, 카메라 앱이 켜져 있는지 확인해 주세요. " +
                "(IP가 바뀌었으면 연동 해제 후 QR을 다시 찍어주세요)"
        }
    }

    /// "누르고 말하기" (누르는 동안 true).
    func setTalking(_ on: Bool) {
        let on = on && connected && client.hasMic
        guard talking != on else { return }
        talking = on
        client.setTalking(on)
    }

    func disconnect() {
        setTalking(false)
        connected = false
        connectTask?.cancel()
        connectTask = nil
        usage?.finish()
        usage = nil
        client.close()
        currentTrack?.remove(renderer)
        currentTrack = nil
        status = "연결 안 됨"
    }

    private static func text(for state: RTCPeerConnectionState) -> String {
        switch state {
        case .connected: return "연결됨"
        case .failed:
            return CloudSignaling.isAvailable
                ? "연결 실패 (이 망에선 직접 연결이 막혀 있을 수 있어요)"
                : "연결 실패 (같은 와이파이인지 확인)"
        case .disconnected, .closed: return "연결 끊김"
        default: return "연결 중…"
        }
    }
}

/// 뷰어(내 폰) 화면. 카메라를 최대 3대까지 연동해 두고 골라서 본다.
struct ViewerView: View {
    @EnvironmentObject private var store: AppStore
    @StateObject private var model = ViewerModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var scanning = false
    @State private var scanError: String?
    @State private var editingMyName = false
    @State private var renaming = false
    @State private var draft = ""
    @State private var sharing: SavedCamera?
    @State private var confirmUnpair = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("냥캠 🧀").font(.largeTitle.bold())
                    Spacer()
                    Button("👤 \(store.myName)") { draft = store.myName; editingMyName = true }
                        .buttonStyle(.bordered)
                }

                if let camera = store.selectedCamera {
                    cameraPicker
                    pairedCard(camera)
                } else {
                    unpairedCard
                }
                if let scanError { Text(scanError).foregroundStyle(.red).font(.subheadline) }

                LiveActivityDemoCard()

                FloatingCatCard()

                Button("역할 바꾸기") {
                    model.disconnect()
                    store.role = .unset
                }
                .buttonStyle(.bordered)
            }
            .padding(20)
        }
        .onChange(of: scenePhase) { phase in
            model.scenePhaseChanged(phase, camera: store.selectedCamera?.info)
        }
        .sheet(isPresented: $scanning) {
            ZStack(alignment: .top) {
                QRScannerView { raw in
                    scanning = false
                    if let info = PairInfo.parse(raw) {
                        if store.addCamera(info) == .full {
                            scanError = "카메라는 \(AppStore.maxCameras)대까지 연동할 수 있어요. 하나를 연동 해제한 뒤 추가해 주세요."
                        }
                    } else {
                        scanError = "냥캠 카메라 QR이 아니에요"
                    }
                }
                .ignoresSafeArea()
                Text("카메라 폰 화면의 QR을 비춰주세요")
                    .foregroundStyle(.white)
                    .padding(10)
                    .background(.black.opacity(0.6), in: Capsule())
                    .padding(.top, 40)
            }
        }
        .sheet(item: $sharing) { camera in
            InviteQrSheet(camera: camera)
        }
        .alert("내 별명 (카메라 폰에 보여요)", isPresented: $editingMyName) {
            TextField("예: 엄마, 아빠", text: $draft)
            Button("저장") { store.setMyName(draft) }
            Button("취소", role: .cancel) {}
        }
        .alert("카메라 별명 (나만 보여요)", isPresented: $renaming) {
            TextField(store.selectedCamera?.info.name ?? "", text: $draft)
            Button("저장") { if let id = store.selectedId { store.renameCamera(id, alias: draft) } }
            Button("취소", role: .cancel) {}
        }
        .alert("'\(store.selectedCamera?.displayName ?? "")' 연동을 해제할까요?", isPresented: $confirmUnpair) {
            Button("해제", role: .destructive) {
                model.disconnect()
                if let id = store.selectedId { store.removeCamera(id) }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("다시 보려면 QR을 다시 찍어야 해요.")
        }
    }

    private func startScan() {
        scanError = nil
        scanning = true
    }

    /// 연동한 카메라 고르기 (+ 3대 미만이면 추가 버튼).
    private var cameraPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.cameras) { cam in
                    let selected = cam.id == store.selectedCamera?.id
                    Button(cam.displayName) { store.select(cam.id) }
                        .buttonStyle(.bordered)
                        .tint(selected ? .accentColor : .gray)
                        .fontWeight(selected ? .bold : .regular)
                }
                if store.cameras.count < AppStore.maxCameras {
                    Button("+ 카메라 추가", action: startScan).buttonStyle(.bordered)
                }
            }
        }
    }

    private var unpairedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("📡 실시간 보기").font(.headline)
            Text("아직 연동된 카메라가 없어요. 카메라 폰 화면의 QR을 찍어주세요.")
            Button("카메라 연동하기 (QR 스캔)", action: startScan)
                .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func pairedCard(_ camera: SavedCamera) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("📡 \(camera.displayName)").font(.headline)
                    if camera.alias != nil, camera.alias != camera.info.name {
                        Text("카메라 이름: \(camera.info.name)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("별명") { draft = camera.displayName; renaming = true }
            }
            VideoView(renderer: model.renderer)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(model.status).font(.caption)
            TalkButton(model: model)
            HStack {
                Button("다시 연결") { model.connect(to: camera.info) }.buttonStyle(.borderedProminent)
                Button("끊기") { model.disconnect() }.buttonStyle(.bordered)
            }
            HStack {
                Button("가족 초대 QR") { sharing = camera }
                Spacer()
                Button("연동 해제", role: .destructive) { confirmUnpair = true }
            }
            .font(.subheadline)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        // 고른 카메라가 바뀌거나 QR을 다시 찍으면(키 변경) 자동 연결. 이름·별명만 바뀌면 그대로.
        .task(id: "\(camera.id):\(camera.info.key)") { model.connect(to: camera.info) }
    }
}

/// "누르고 말하기": 누르는 동안만 내 목소리가 카메라 폰 스피커로 나간다 (떼면 바로 꺼짐).
/// 처음 누를 때 마이크 권한을 묻는다. 잡음·에코 제거는 아이폰 음성 처리 + WebRTC가 해 준다.
private struct TalkButton: View {
    @ObservedObject var model: ViewerModel
    @State private var pressing = false
    @State private var micMessage: String?

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(color, in: RoundedRectangle(cornerRadius: 24))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            guard !pressing else { return }
                            pressing = true
                            press()
                        }
                        .onEnded { _ in
                            pressing = false
                            model.setTalking(false)
                        }
                )
                .allowsHitTesting(model.connected)
            if let micMessage { Text(micMessage).font(.caption).foregroundStyle(.secondary) }
        }
    }

    /// 마이크 권한은 이 버튼을 처음 누를 때만 묻는다 (연결만 해서는 묻지 않는다).
    private func press() {
        if RTC.micGranted && model.hasMic {
            micMessage = nil
            model.setTalking(true)
        } else if RTC.micGranted {
            // 권한은 있는데 권한 받기 전에 연결된 상태 → 마이크를 붙여 다시 연결.
            micMessage = "마이크를 연결하는 중이에요. 연결되면 다시 눌러주세요"
            model.reconnectWithMic()
        } else {
            RTC.requestMic { ok in
                if ok {
                    micMessage = "마이크를 연결하는 중이에요. 연결되면 누르고 있는 동안 말하면 돼요"
                    model.reconnectWithMic()
                } else {
                    micMessage = "말하기를 쓰려면 설정 > 냥캠에서 마이크를 허용해 주세요"
                }
            }
        }
    }

    private var label: String {
        if !model.connected { return "🎤 연결되면 말할 수 있어요" }
        return model.talking ? "🔴 말하는 중… (떼면 꺼져요)" : "🎤 누르고 있는 동안 말하기"
    }

    private var color: Color {
        if !model.connected { return .gray.opacity(0.5) }
        return model.talking ? .red : .accentColor
    }
}

/// 가족에게 보여줄 카메라 연동 QR (카메라 폰의 QR과 같은 내용).
private struct InviteQrSheet: View {
    let camera: SavedCamera
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Text("가족 초대 QR").font(.title2.bold())
            Text("가족 폰의 냥캠 앱(또는 기본 카메라)으로 찍으면 '\(camera.info.name)'을 같이 볼 수 있어요. " +
                 "한 카메라는 \(AppStore.maxViewers)명까지 볼 수 있어요.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            if let image = QR.image(for: camera.info.uri) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 240, height: 240)
                    .padding(12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 12))
            }
            Button("닫기") { dismiss() }.buttonStyle(.borderedProminent)
        }
        .padding(24)
        .presentationDetents([.medium, .large])
    }
}
