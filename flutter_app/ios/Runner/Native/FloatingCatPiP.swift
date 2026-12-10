import AVKit
import Flutter
import UIKit

/// 아이폰에서 "어떤 앱을 쓰든 화면 위에 떠 있는 치즈".
/// iOS는 다른 앱 위에 그림을 못 띄우지만 PIP 창은 예외라서,
/// 목업 애니메이션 48컷(PipFrames/pip0~47, tools/live_frames로 생성)을 10fps 영상처럼
/// AVSampleBufferDisplayLayer에 흘려 넣고 그 레이어를 PIP로 띄운다.
@MainActor
final class FloatingCat: NSObject {
    static let shared = FloatingCat()

    private(set) var active = false
    let displayLayer = AVSampleBufferDisplayLayer()
    private var pip: AVPictureInPictureController?
    private var classicFrames: [CVPixelBuffer] = []
    private var nanoCache: [String: [CVPixelBuffer]] = [:]
    private var frames: [CVPixelBuffer] = []
    private var animMode = "play"
    private var skin = "nanobanana"
    private var breed = "cheese_tabby"
    private var isViewerMode = false
    private var aiDeveloperMode = false
    private var aiDetected = false
    private var aiAnimMode = "walk"
    private var index = 0

    private var resolvedAnimMode: String {
        aiDeveloperMode ? (aiDetected ? aiAnimMode : "walk") : animMode
    }

    private func normalizeMode(_ mode: String) -> String {
        switch mode {
        case "walk", "산책", "산책 중": return "walk"
        case "hospital", "병원", "병원에 있어요": return "hospital"
        case "sleep", "잠", "자는 중", "자리 비움": return "sleep"
        case "home", "집", "집에 있어요", "캣타워": return "home"
        case "bath", "목욕", "목욕 중", "샤워": return "bath"
        case "eat", "밥", "간식", "식사": return "eat"
        case "groom", "그루밍", "세수": return "groom"
        default: return "play"
        }
    }
    private var timer: Timer?
    private let keepAlive = SilentKeepAlive()
    private var lastError: String?

    private override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        classicFrames = (0..<48).compactMap { UIImage(named: "pip\($0)").flatMap(Self.pixelBuffer) }
        rebuildFrames()
    }

    func setMode(_ mode: String) {
        let norm = normalizeMode(mode)
        guard animMode != norm else { return }
        animMode = norm
        rebuildFrames()
    }

    func setViewerMode(_ on: Bool) {
        isViewerMode = on
        if !on {
            active = false
            pip?.stopPictureInPicture()
            timer?.invalidate()
            timer = nil
            keepAlive.stop()
        } else if pip != nil && timer == nil {
            keepAlive.start()
            startFrames()
        }
    }

    func setAiDeveloperMode(_ on: Bool) {
        guard aiDeveloperMode != on else { return }
        aiDeveloperMode = on
        rebuildFrames()
    }

    func updateAiDetection(detected: Bool, mode: String) {
        let norm = normalizeMode(mode)
        let nextMode = detected ? norm : "walk"
        guard aiDetected != detected || aiAnimMode != nextMode else { return }
        aiDetected = detected
        aiAnimMode = nextMode
        if aiDeveloperMode { rebuildFrames() }
    }

    func setSkin(_ raw: String) {
        let norm = (raw == "classic") ? "classic" : "nanobanana"
        guard skin != norm else { return }
        skin = norm
        rebuildFrames()
    }

    func setBreed(_ raw: String) {
        let norm = raw.isEmpty ? "cheese_tabby" : raw
        guard breed != norm else { return }
        breed = norm
        rebuildFrames()
    }

    private func rebuildFrames() {
        let activeMode = resolvedAnimMode
        if skin == "nanobanana" {
            let key = "\(skin)_\(breed)_\(activeMode)"
            if let cached = nanoCache[key], !cached.isEmpty {
                frames = cached
            } else {
                let built = Self.buildNanoFrames(mode: activeMode, skin: skin, breed: breed)
                if !built.isEmpty {
                    nanoCache[key] = built
                    frames = built
                } else {
                    frames = classicFrames
                }
            }
        } else {
            let key = "classic_\(breed)_\(activeMode)"
            if let cached = nanoCache[key], !cached.isEmpty {
                frames = cached
            } else {
                let built = Self.buildNanoFrames(mode: activeMode, skin: "classic", breed: breed)
                if !built.isEmpty {
                    nanoCache[key] = built
                    frames = built
                } else {
                    frames = classicFrames
                }
            }
        }
        if !frames.isEmpty {
            index = index % frames.count
        }
    }

    var supported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    /// 화면 안의 미리보기 레이어(Flutter 화면의 네이티브 뷰)가 붙은 뒤 한 번 호출된다.
    func prepare() {
        guard pip == nil, supported else { return }
        keepAlive.start() // PIP는 재생 중인 오디오 세션(.playback)이 있어야 뜬다
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        // 앱을 홈으로 내리면 자동으로 떠다니는 창으로 바뀐다.
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.requiresLinearPlayback = true
        pip = controller
        startFrames()
    }

    /// 켜기/끄기. 안내 문구가 있으면 돌려준다.
    func toggle() -> String? {
        guard isViewerMode else {
            if let pip, pip.isPictureInPictureActive { pip.stopPictureInPicture() }
            return "보는 폰 모드에서만 켤 수 있어요"
        }
        guard let pip else { return supported ? "잠깐 뒤 다시 눌러주세요 (준비 중)" : "이 기기는 PIP를 지원하지 않아요" }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else if pip.isPictureInPicturePossible {
            pip.startPictureInPicture()
        } else {
            return "잠깐 뒤 다시 눌러주세요 (준비 중)"
        }
        defer { lastError = nil }
        return lastError
    }

    private func startFrames() {
        guard !frames.isEmpty else { lastError = "고양이 그림을 못 찾았어요"; return }
        timer?.invalidate()
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pushFrame() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        pushFrame()
    }

    private func pushFrame() {
        if displayLayer.status == .failed { displayLayer.flush() }
        guard let sample = Self.sampleBuffer(frames[index]) else { return }
        index = (index + 1) % frames.count
        displayLayer.enqueue(sample)
    }

    // MARK: - 그림 → 영상 프레임

    private static func pixelBuffer(_ image: UIImage) -> CVPixelBuffer? {
        guard let cg = image.cgImage else { return nil }
        let w = cg.width, h = cg.height
        var pb: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        guard CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb) == kCVReturnSuccess,
              let pb else { return nil }
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pb), width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return pb
    }

    private static let nanoBodyPartNames: Set<String> = ["head", "head_sleep", "torso", "tail", "leg_front", "leg_hind"]
    private static var nanoPartsCache: [String: CGImage] = [:]
    private static var loadedNanoBreeds: Set<String> = []
    private static var propsLoaded = false
    private static var activeNanoBreed = "cheese_tabby"

    private static func ensureNanoParts(breed: String) {
        if !propsLoaded {
            propsLoaded = true
            for n in ["wand", "ball", "butterfly", "medkit", "heart", "head", "head_sleep", "torso", "tail", "leg_front", "leg_hind"] {
                let key = FlutterDartProject.lookupKey(forAsset: "assets/cat_parts/\(n).png")
                if let path = Bundle.main.path(forResource: key, ofType: nil),
                   let img = UIImage(contentsOfFile: path)?.cgImage {
                    nanoPartsCache[n] = img
                }
            }
        }
        let b = breed.isEmpty ? "cheese_tabby" : breed
        if !loadedNanoBreeds.contains(b) {
            loadedNanoBreeds.insert(b)
            for n in nanoBodyPartNames {
                let key = FlutterDartProject.lookupKey(forAsset: "assets/cat_parts/\(b)/\(n).png")
                if let path = Bundle.main.path(forResource: key, ofType: nil),
                   let img = UIImage(contentsOfFile: path)?.cgImage {
                    nanoPartsCache["\(b)/\(n)"] = img
                }
            }
        }
    }

    private static func getNanoPart(_ name: String) -> CGImage? {
        if nanoBodyPartNames.contains(name) {
            return nanoPartsCache["\(activeNanoBreed)/\(name)"]
                ?? nanoPartsCache["cheese_tabby/\(name)"]
                ?? nanoPartsCache[name]
        }
        return nanoPartsCache[name]
    }

    private static func buildNanoFrames(mode: String, skin: String, breed: String) -> [CVPixelBuffer] {
        if skin == "nanobanana" {
            activeNanoBreed = breed.isEmpty ? "cheese_tabby" : breed
            ensureNanoParts(breed: activeNanoBreed)
            if getNanoPart("torso") == nil { return [] }
        }
        let w = 240
        let h = 190
        let count = 24
        var out: [CVPixelBuffer] = []
        let cs = CGColorSpaceCreateDeviceRGB()
        for i in 0..<count {
            var pb: CVPixelBuffer?
            let attrs: [CFString: Any] = [
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true,
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
            ]
            guard CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb) == kCVReturnSuccess,
                  let buf = pb else { continue }
            CVPixelBufferLockBaseAddress(buf, [])
            if let ctx = CGContext(
                data: CVPixelBufferGetBaseAddress(buf),
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buf),
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) {
                // UIKit y-down 좌표계로 변환
                ctx.translateBy(x: 0, y: CGFloat(h))
                ctx.scaleBy(x: 1, y: -1)
                ctx.setFillColor(red: 0.96, green: 0.97, blue: 0.98, alpha: 1)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                if skin == "nanobanana" {
                    drawNanoFrame(ctx: ctx, mode: mode, t: Double(i) * 0.1)
                } else {
                    drawClassicPipFrame(ctx: ctx, mode: mode, breed: breed, t: Double(i) * 0.1)
                }
            }
            CVPixelBufferUnlockBaseAddress(buf, [])
            out.append(buf)
        }
        return out
    }

    private static func drawPartCG(_ ctx: CGContext, _ name: String, wx: CGFloat, wy: CGFloat, dw: CGFloat, dh: CGFloat, px: CGFloat, py: CGFloat, rotDeg: Double, darken: Bool = false) {
        guard let img = getNanoPart(name) else { return }
        let apx = dw * px
        let apy = dh * py
        ctx.saveGState()
        ctx.translateBy(x: wx, y: wy)
        if abs(rotDeg) > 0.001 {
            ctx.rotate(by: CGFloat(rotDeg * .pi / 180.0))
        }
        if darken { ctx.setAlpha(0.84) }
        // y-down 안에서 이미지가 뒤집히지 않도록 로컬 y 뒤집기
        ctx.saveGState()
        ctx.translateBy(x: -apx, y: dh - apy)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: dw, height: dh))
        ctx.restoreGState()
        ctx.restoreGState()
    }

    private static func drawTorsoCG(_ ctx: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) {
        guard let img = getNanoPart("torso") else { return }
        ctx.saveGState()
        ctx.translateBy(x: x, y: y + h)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    private static func drawNanoFrame(ctx: CGContext, mode: String, t: Double) {
        switch mode {
        case "sleep":
            let breath = (sin(t * 2.0) + 1.0) * 0.5
            ctx.setFillColor(red: 0.808, green: 0.886, blue: 0.980, alpha: 1)
            ctx.fillEllipse(in: CGRect(x: 42, y: 124, width: 168, height: 48))
            drawPartCG(ctx, "tail", wx: 178, wy: 138, dw: 38, dh: 50, px: 0.18, py: 0.88, rotDeg: 72 + sin(t * 1.4) * 4.5)
            drawTorsoCG(ctx, x: 85, y: 100, w: 114, h: 60)
            drawPartCG(ctx, "leg_front", wx: 128, wy: 146, dw: 16, dh: 36, px: 0.50, py: 0.18, rotDeg: 84, darken: true)
            drawPartCG(ctx, "leg_front", wx: 142, wy: 148, dw: 16, dh: 36, px: 0.50, py: 0.18, rotDeg: 86)
            drawPartCG(ctx, "head_sleep", wx: 108, wy: CGFloat(123 - breath * 1.6), dw: 100, dh: 81, px: 0.52, py: 0.86, rotDeg: -3 + breath * 2.2)
        case "walk":
            let phase = t * 7.2
            let swing = sin(phase) * 24.0
            let bob = CGFloat(-abs(sin(phase)) * 4.5)
            drawPartCG(ctx, "leg_front", wx: 104, wy: 127 + bob, dw: 17, dh: 42, px: 0.50, py: 0.18, rotDeg: swing, darken: true)
            drawPartCG(ctx, "leg_hind", wx: 158, wy: 125 + bob, dw: 24, dh: 43, px: 0.50, py: 0.22, rotDeg: -swing, darken: true)
            drawPartCG(ctx, "tail", wx: 184, wy: 114 + bob, dw: 38, dh: 50, px: 0.18, py: 0.88, rotDeg: -6 + sin(phase * 0.8) * 12)
            drawTorsoCG(ctx, x: 85, y: 92 + bob, w: 114, h: 60)
            drawPartCG(ctx, "leg_front", wx: 124, wy: 127 + bob, dw: 18, dh: 44, px: 0.50, py: 0.18, rotDeg: -swing)
            drawPartCG(ctx, "leg_hind", wx: 174, wy: 126 + bob, dw: 25, dh: 44, px: 0.50, py: 0.22, rotDeg: swing)
            drawPartCG(ctx, "head", wx: 109, wy: 103 + bob * 0.85, dw: 100, dh: 81, px: 0.52, py: 0.86, rotDeg: sin(phase) * 3.5)
            drawPartCG(ctx, "butterfly", wx: CGFloat(44 + sin(t * 2.8) * 6), wy: CGFloat(44 + cos(t * 3.6) * 7), dw: 36, dh: 36, px: 0.5, py: 0.5, rotDeg: 0)
        case "hospital":
            let headRot = sin(t * 1.9) * 3.8
            drawPartCG(ctx, "medkit", wx: 48, wy: 144, dw: 44, dh: 52, px: 0.5, py: 0.5, rotDeg: 0)
            drawPartCG(ctx, "leg_front", wx: 110, wy: 128, dw: 17, dh: 41, px: 0.50, py: 0.18, rotDeg: 4, darken: true)
            drawPartCG(ctx, "tail", wx: 184, wy: 124, dw: 38, dh: 50, px: 0.18, py: 0.88, rotDeg: -8 + sin(t * 2.2) * 5)
            drawTorsoCG(ctx, x: 87, y: 98, w: 112, h: 59)
            drawPartCG(ctx, "leg_hind", wx: 174, wy: 128, dw: 25, dh: 44, px: 0.50, py: 0.22, rotDeg: -6)
            drawPartCG(ctx, "leg_front", wx: 125, wy: 127, dw: 18, dh: 44, px: 0.50, py: 0.18, rotDeg: -4)
            drawPartCG(ctx, "head", wx: 112, wy: 109, dw: 100, dh: 81, px: 0.52, py: 0.86, rotDeg: headRot)
            drawPartCG(ctx, "heart", wx: 186, wy: CGFloat(42 + sin(t * 2.4) * 3.5), dw: 24, dh: 22, px: 0.5, py: 0.5, rotDeg: 0)
        default:
            let armRaise = max(0.0, sin(t * 5.0))
            let bob = CGFloat(-abs(sin(t * 2.5)) * 2.2)
            let ballSlide = CGFloat(sin(t * 2.5) * 8.0)
            drawPartCG(ctx, "wand", wx: 20, wy: 82, dw: 64, dh: 68, px: 0.14, py: 0.88, rotDeg: -6 + sin(t * 2.8) * 10)
            drawPartCG(ctx, "leg_front", wx: 108, wy: 127 + bob, dw: 17, dh: 41, px: 0.50, py: 0.18, rotDeg: 6, darken: true)
            drawPartCG(ctx, "tail", wx: 184, wy: 122 + bob, dw: 40, dh: 52, px: 0.18, py: 0.88, rotDeg: sin(t * 4.4) * 14)
            drawTorsoCG(ctx, x: 85, y: 96 + bob, w: 114, h: 60)
            drawPartCG(ctx, "leg_hind", wx: 174, wy: 127 + bob, dw: 25, dh: 44, px: 0.50, py: 0.22, rotDeg: -6)
            drawPartCG(ctx, "leg_front", wx: 123, wy: 126 + bob, dw: 18, dh: 44, px: 0.50, py: 0.18, rotDeg: armRaise * 50)
            drawPartCG(ctx, "head", wx: 110, wy: 108 + bob, dw: 100, dh: 81, px: 0.52, py: 0.86, rotDeg: sin(t * 2.5) * 4 - armRaise * 3.5)
            drawPartCG(ctx, "ball", wx: 62 + ballSlide, wy: 155, dw: 42, dh: 30, px: 0.42, py: 0.50, rotDeg: sin(t * 2.5) * -35)
        }
    }

    private static func pipPalette(_ breed: String) -> (fur: UIColor, fur2: UIColor, muzzle: UIColor, eye: UIColor) {
        switch breed {
        case "mackerel_tabby": return (UIColor(red: 0.60, green: 0.64, blue: 0.70, alpha: 1), UIColor(red: 0.28, green: 0.32, blue: 0.38, alpha: 1), UIColor(white: 0.97, alpha: 1), UIColor(red: 0.42, green: 0.80, blue: 0.47, alpha: 1))
        case "tuxedo": return (UIColor(red: 0.15, green: 0.18, blue: 0.22, alpha: 1), UIColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 1), .white, UIColor(red: 1, green: 0.79, blue: 0.28, alpha: 1))
        case "siamese": return (UIColor(red: 0.95, green: 0.90, blue: 0.83, alpha: 1), UIColor(red: 0.29, green: 0.20, blue: 0.16, alpha: 1), UIColor(red: 0.29, green: 0.20, blue: 0.16, alpha: 1), UIColor(red: 0.30, green: 0.66, blue: 1, alpha: 1))
        case "ragdoll": return (UIColor(red: 0.97, green: 0.96, blue: 0.95, alpha: 1), UIColor(red: 0.42, green: 0.33, blue: 0.27, alpha: 1), .white, UIColor(red: 0.31, green: 0.66, blue: 1, alpha: 1))
        case "russian_blue": return (UIColor(red: 0.43, green: 0.48, blue: 0.55, alpha: 1), UIColor(red: 0.32, green: 0.37, blue: 0.44, alpha: 1), UIColor(red: 0.55, green: 0.60, blue: 0.67, alpha: 1), UIColor(red: 0.18, green: 0.80, blue: 0.44, alpha: 1))
        case "bombay": return (UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1), UIColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1), UIColor(red: 0.17, green: 0.19, blue: 0.24, alpha: 1), UIColor(red: 1, green: 0.69, blue: 0.13, alpha: 1))
        case "turkish_angora", "persian": return (UIColor(white: 0.99, alpha: 1), UIColor(red: 0.85, green: 0.88, blue: 0.92, alpha: 1), .white, UIColor(red: 0.23, green: 0.62, blue: 1, alpha: 1))
        case "sphynx": return (UIColor(red: 0.95, green: 0.81, blue: 0.76, alpha: 1), UIColor(red: 0.79, green: 0.59, blue: 0.52, alpha: 1), UIColor(red: 0.98, green: 0.91, blue: 0.87, alpha: 1), UIColor(red: 0.30, green: 0.66, blue: 1, alpha: 1))
        default: return (UIColor(red: 1, green: 0.66, blue: 0.25, alpha: 1), UIColor(red: 0.87, green: 0.49, blue: 0.11, alpha: 1), UIColor(red: 1, green: 0.96, blue: 0.90, alpha: 1), UIColor(red: 0.08, green: 0.11, blue: 0.14, alpha: 1))
        }
    }

    private static func drawClassicPipFrame(ctx: CGContext, mode: String, breed: String, t: Double) {
        let pal = pipPalette(breed)
        let bob = CGFloat(sin(t * 3.0) * 3.0)
        if mode == "bath" {
            ctx.setFillColor(UIColor(red: 0.55, green: 0.77, blue: 1.0, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 64, y: 118, width: 120, height: 48))
        } else if mode == "home" {
            ctx.setFillColor(UIColor(red: 0.84, green: 0.66, blue: 0.49, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 56, y: 126, width: 136, height: 12))
        }
        ctx.setFillColor(pal.fur.cgColor)
        ctx.fillEllipse(in: CGRect(x: 92, y: 92 + bob, width: 96, height: 54))
        ctx.fillEllipse(in: CGRect(x: 68, y: 58 + bob, width: 64, height: 52))
        ctx.setFillColor(pal.muzzle.cgColor)
        ctx.fillEllipse(in: CGRect(x: 84, y: 86 + bob, width: 30, height: 18))
        ctx.setFillColor(pal.eye.cgColor)
        ctx.fillEllipse(in: CGRect(x: 80, y: 74 + bob, width: 10, height: 12))
        ctx.fillEllipse(in: CGRect(x: 108, y: 74 + bob, width: 10, height: 12))
    }

    private static func sampleBuffer(_ pb: CVPixelBuffer) -> CMSampleBuffer? {
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pb, formatDescriptionOut: &format)
        guard let format else { return nil }
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 10),
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: pb, formatDescription: format, sampleTiming: &timing, sampleBufferOut: &sample
        )
        if let sample, let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sample
    }
}

extension FloatingCat: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        Task { @MainActor in active = true; lastError = nil }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        Task { @MainActor in active = false }
    }

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in lastError = "못 띄웠어요: \(error.localizedDescription)" }
    }
}

/// 실시간 영상처럼 동작: 끝이 없는 시간 범위, 항상 재생 중.
extension FloatingCat: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {}

    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool { false }

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                skipByInterval skipInterval: CMTime,
                                                completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

/// Flutter 화면 안의 미리보기 (viewType "catcam/pip-preview"). PIP는 화면에 붙어 있는 레이어에서만 시작할 수 있다.
final class PipPreviewFactory: NSObject, FlutterPlatformViewFactory {
    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        // Flutter는 플랫폼 뷰를 메인 스레드에서 만든다
        MainActor.assumeIsolated { PipPreview(frame: frame) }
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        FlutterStandardMessageCodec.sharedInstance()
    }
}

private final class PipPreview: NSObject, FlutterPlatformView {
    private let host: LayerView

    @MainActor
    init(frame: CGRect) {
        host = LayerView(frame: frame)
        super.init()
        host.backgroundColor = .black
        host.displayLayer = FloatingCat.shared.displayLayer
        Task { @MainActor in FloatingCat.shared.prepare() }
    }

    func view() -> UIView { host }

    final class LayerView: UIView {
        var displayLayer: AVSampleBufferDisplayLayer? {
            didSet {
                oldValue?.removeFromSuperlayer()
                if let displayLayer { layer.addSublayer(displayLayer) }
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            displayLayer?.frame = bounds
        }
    }
}
