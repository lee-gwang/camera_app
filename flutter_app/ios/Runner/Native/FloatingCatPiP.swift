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
    private var frames: [CVPixelBuffer] = []
    private var index = 0
    private var timer: Timer?
    private let keepAlive = SilentKeepAlive()
    private var lastError: String?

    private override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        frames = (0..<48).compactMap { UIImage(named: "pip\($0)").flatMap(Self.pixelBuffer) }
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
