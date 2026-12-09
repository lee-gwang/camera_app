import ActivityKit
import AVFoundation
import SwiftUI

/// 테스트용: 가짜 "치즈 감지" 상태로 Live Activity를 띄우고, 1초마다 frame을 올려서
/// 위젯이 목업 애니메이션 10컷(scene0~9 등)을 차례로 보여주게 한다.
/// 앱을 닫아도(홈으로 나가도) 계속 넘기도록 무음 오디오로 백그라운드에서 깨어 있는다.
/// 나중에 실제 감지가 붙으면 카메라 폰 → (푸시/앱) → 같은 ContentState로 update 하면 된다.
@MainActor
final class CatLiveActivityDemo: ObservableObject {
    @Published private(set) var running = false
    @Published var message: String?

    private var timer: Timer?
    private var frame = 0
    private var napping = false
    private var since = Date()
    private let keepAlive = SilentKeepAlive()

    init() {
        running = !Activity<CatActivityAttributes>.activities.isEmpty
        if running { startTicking() }
    }

    func start() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            message = "설정 → 냥캠 → 실시간 현황(Live Activity)을 켜주세요"
            return
        }
        Task {
            for a in Activity<CatActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
            frame = 0; napping = false; since = Date()
            do {
                _ = try Activity.request(
                    attributes: CatActivityAttributes(catName: "치즈", cameraName: "거실"),
                    content: .init(state: currentState, staleDate: nil)
                )
                running = true
                message = "홈으로 나가서 잠금화면·다이나믹 아일랜드를 보세요 🐱 (앱을 위로 밀어 완전히 끄면 멈춰요)"
                startTicking()
            } catch {
                message = "못 띄웠어요: \(error.localizedDescription)"
            }
        }
    }

    /// 놀기 ↔ 낮잠 전환.
    func toggleNap() {
        napping.toggle()
        since = Date()
        push()
    }

    func stop() {
        timer?.invalidate(); timer = nil
        keepAlive.stop()
        Task {
            for a in Activity<CatActivityAttributes>.activities {
                await a.end(.init(state: currentState, staleDate: nil), dismissalPolicy: .immediate)
            }
            running = false
            message = nil
        }
    }

    private var currentState: CatActivityAttributes.ContentState {
        var s: CatActivityAttributes.ContentState = napping ? .nap(since: since) : .play(pose: 0, since: since)
        s.frame = frame
        return s
    }

    private func startTicking() {
        keepAlive.start()
        timer?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.napping else { return }
                self.frame = (self.frame + 1) % 10
                self.push()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func push() {
        let content = ActivityContent(state: currentState, staleDate: nil)
        Task {
            for a in Activity<CatActivityAttributes>.activities { await a.update(content) }
        }
    }
}

/// 무음을 계속 재생해서 앱이 백그라운드에서도 살아 있게 한다 (UIBackgroundModes: audio).
/// 다른 앱 소리와 섞이게(mixWithOthers) 해서 음악 재생을 끊지 않는다.
final class SilentKeepAlive {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var started = false
    private var observers: [NSObjectProtocol] = []

    init() {
        // 말하기(WebRTC)가 오디오 설정을 바꿨다가 내려놓으면 무음 재생이 멈춰 있으니 다시 켠다.
        // WebRTC가 오디오를 쓰는 동안(RTC.audioInUse)엔 건드리지 않는다 (마이크 설정을 덮어쓰면 말하기가 끊긴다).
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: RTC.audioReleased, object: nil, queue: .main) { [weak self] _ in
            self?.restart()
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in if !RTC.audioInUse { self?.restart() } }
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private func restart() {
        guard started else { return }
        stop()
        start()
    }

    func start() {
        guard !started else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)

            let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)!
            buffer.frameLength = 44_100 // 1초 분량의 0(무음)
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            try engine.start()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
            started = true
        } catch {
            print("SilentKeepAlive 실패: \(error)")
        }
    }

    func stop() {
        guard started else { return }
        player.stop()
        engine.stop()
        engine.detach(player)
        started = false
    }
}

/// 뷰어 화면에 붙는 테스트 카드.
struct LiveActivityDemoCard: View {
    @StateObject private var demo = CatLiveActivityDemo()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("🐱 라이브 액티비티 (테스트)").font(.headline)
            Text("실제 감지 대신 귀여운 치즈를 잠금화면·다이나믹 아일랜드에 띄워요.")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack {
                if demo.running {
                    Button("놀기/낮잠") { demo.toggleNap() }.buttonStyle(.borderedProminent)
                    Button("끄기") { demo.stop() }.buttonStyle(.bordered)
                } else {
                    Button("띄우기") { demo.start() }.buttonStyle(.borderedProminent)
                }
            }
            if let m = demo.message { Text(m).font(.caption) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
