import ActivityKit
import AVFoundation
import UIKit

/// WebRTC(flutter_webrtc)가 오디오를 쓰는지. Dart가 NativeBridge.setRtcAudioInUse로 알려 준다.
/// 쓰는 동안엔 무음 재생이 오디오 설정을 덮어쓰지 않는다 (덮어쓰면 말하기가 끊긴다).
@MainActor
enum RtcAudio {
    static let released = Notification.Name("catcam.audioReleased")
    private(set) static var inUse = false

    static func set(_ on: Bool) {
        guard inUse != on else { return }
        inUse = on
        if !on {
            // WebRTC가 오디오를 다 내려놓은 뒤에 무음 재생을 다시 켠다.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if !inUse { NotificationCenter.default.post(name: released, object: nil) }
            }
        }
    }
}

/// 테스트용: 가짜 "치즈 감지" 상태로 Live Activity를 띄우고, 1초마다 frame을 올려서
/// 위젯이 목업 애니메이션 10컷(scene0~9 등)을 차례로 보여주게 한다.
/// 앱을 닫아도(홈으로 나가도) 계속 넘기도록 무음 오디오로 백그라운드에서 깨어 있는다.
@available(iOS 16.2, *)
@MainActor
final class CatLiveActivityDemo {
    static let shared = CatLiveActivityDemo()

    private var timer: Timer?
    private var frame = 0
    private var napping = false
    private var animMode = "play"
    private var skin = "nanobanana"
    private var breed = "cheese_tabby"
    private var isViewerMode = false
    private var aiDeveloperMode = false
    private var aiDetected = false
    private var aiAnimMode = "walk"
    private var since = Date()

    private var resolvedAnimMode: String {
        aiDeveloperMode ? (aiDetected ? aiAnimMode : "walk") : animMode
    }
    /// 기록 탭의 지금 상태 (Flutter → NativeBridge.setPetStatus).
    private var pet: (text: String, since: Date, by: String)?
    private let keepAlive = SilentKeepAlive()

    private init() {
        if running { startTicking() }
    }

    var running: Bool { !Activity<CatActivityAttributes>.activities.isEmpty }

    /// 성공하면 nil, 아니면 안내 문구.
    func start() async -> String? {
        guard isViewerMode else {
            return "보는 폰 모드에서만 켤 수 있어요"
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return "설정 → 냥캠 → 실시간 현황(Live Activity)을 켜주세요"
        }
        for a in Activity<CatActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        frame = 0; since = Date()
        do {
            _ = try Activity.request(
                attributes: CatActivityAttributes(catName: "치즈", cameraName: "거실"),
                content: .init(state: currentState, staleDate: nil)
            )
            startTicking()
            return nil
        } catch {
            return "못 띄웠어요: \(error.localizedDescription)"
        }
    }

    /// 놀기 ↔ 낮잠 전환.
    func toggleNap() {
        napping.toggle()
        animMode = napping ? "sleep" : "play"
        since = Date()
        push()
    }

    func setMode(_ mode: String) {
        let norm: String
        switch mode {
        case "walk", "산책", "산책 중": norm = "walk"
        case "hospital", "병원", "병원에 있어요": norm = "hospital"
        case "sleep", "잠", "자는 중", "자리 비움": norm = "sleep"
        case "home", "집", "집에 있어요", "캣타워": norm = "home"
        case "bath", "목욕", "목욕 중", "샤워": norm = "bath"
        case "eat", "밥", "간식", "식사": norm = "eat"
        case "groom", "그루밍", "세수": norm = "groom"
        default: norm = "play"
        }
        animMode = norm
        napping = (norm == "sleep")
        since = Date()
        FloatingCat.shared.setMode(norm)
        if running { push() }
    }

    func setSkin(_ raw: String) {
        let norm = (raw == "classic") ? "classic" : "nanobanana"
        guard skin != norm else { return }
        skin = norm
        FloatingCat.shared.setSkin(norm)
        if running { push() }
    }

    func setBreed(_ raw: String) {
        let norm = raw.isEmpty ? "cheese_tabby" : raw
        guard breed != norm else { return }
        breed = norm
        FloatingCat.shared.setBreed(norm)
        if running { push() }
    }

    /// 반려동물 지금 상태가 바뀌면 Live Activity 문구를 바꾼다. nil이면 감지 문구로 돌아간다.
    func setPet(text: String?, since: Date, by: String) {
        if let text, !text.isEmpty { pet = (text, since, by) } else { pet = nil }
        if running { push() }
    }

    func stop() async {
        timer?.invalidate(); timer = nil
        keepAlive.stop()
        for a in Activity<CatActivityAttributes>.activities {
            await a.end(.init(state: currentState, staleDate: nil), dismissalPolicy: .immediate)
        }
    }

    func setViewerMode(_ on: Bool) async {
        isViewerMode = on
        if !on {
            await stop()
        }
    }

    func setAiDeveloperMode(_ on: Bool) {
        guard aiDeveloperMode != on else { return }
        aiDeveloperMode = on
        if running { push() }
    }

    func updateAiDetection(detected: Bool, mode: String) {
        let norm: String
        switch mode {
        case "walk", "산책", "산책 중": norm = "walk"
        case "hospital", "병원", "병원에 있어요": norm = "hospital"
        case "sleep", "잠", "자는 중", "자리 비움": norm = "sleep"
        case "home", "집", "집에 있어요", "캣타워": norm = "home"
        case "bath", "목욕", "목욕 중", "샤워": norm = "bath"
        case "eat", "밥", "간식", "식사": norm = "eat"
        case "groom", "그루밍", "세수": norm = "groom"
        default: norm = "play"
        }
        let nextMode = detected ? norm : "walk"
        guard aiDetected != detected || aiAnimMode != nextMode else { return }
        aiDetected = detected
        aiAnimMode = nextMode
        if aiDeveloperMode && running { push() }
    }

    private var currentState: CatActivityAttributes.ContentState {
        var s: CatActivityAttributes.ContentState = napping ? .nap(since: since) : .play(pose: frame % 3, since: since)
        let activeMode = resolvedAnimMode
        let isDevWalk = aiDeveloperMode && !aiDetected
        if isDevWalk {
            s = .play(pose: frame % 3, since: since)
        }
        s.frame = frame
        s.animMode = activeMode
        s.skin = skin
        s.breed = breed
        if isDevWalk || !napping {
            switch activeMode {
            case "walk":
                s.message = aiDeveloperMode ? "AI 대기 중 · 치즈 산책" : "치즈가 산책 중이에요"
                s.detail = aiDeveloperMode ? "미감지 기본 산책" : "하네스 산책"
            case "hospital":
                s.message = "치즈가 병원 진료를 받고 있어요"
                s.detail = "넥카라 회복 중"
            case "home":
                s.message = "치즈가 캣타워에서 쉬고 있어요"
                s.detail = "집에서 휴식 중"
            case "bath":
                s.message = "치즈가 거품 목욕 중이에요"
                s.detail = "샤워·목욕 중"
            case "eat":
                s.message = "치즈가 밥을 맛있게 먹고 있어요"
                s.detail = "식사·간식 시간"
            case "groom":
                s.message = "치즈가 예쁘게 그루밍 중이에요"
                s.detail = "세수·단장 중"
            default:
                break
            }
        }
        if let pet {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            s.message = "치즈 \(pet.text)"
            s.detail = "\(f.string(from: pet.since))부터 · \(pet.by)"
            s.since = pet.since
            s.petStatus = pet.text
        }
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
@MainActor
final class SilentKeepAlive {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var started = false
    private var observers: [NSObjectProtocol] = []

    init() {
        // 말하기(WebRTC)가 오디오 설정을 바꿨다가 내려놓으면 무음 재생이 멈춰 있으니 다시 켠다.
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: RtcAudio.released, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.restart() }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in if !RtcAudio.inUse { self?.restart() } }
        })
    }

    private func restart() {
        guard started else { return }
        stop()
        start()
    }

    func start() {
        guard !started else { return }
        // WebRTC가 오디오를 쓰는 중이면 설정을 건드리지 않는다 (끝나면 released로 다시 불린다).
        if RtcAudio.inUse { started = true; return }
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
        if engine.attachedNodes.contains(player) { engine.detach(player) }
        started = false
    }
}
