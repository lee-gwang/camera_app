import SwiftUI
import WebRTC

/// WebRTC 영상을 그리는 SwiftUI 뷰. [renderer]를 트랙에 add 해주면 된다.
struct VideoView: UIViewRepresentable {
    let renderer: RTCMTLVideoView

    func makeUIView(context: Context) -> RTCMTLVideoView {
        renderer.videoContentMode = .scaleAspectFit
        renderer.backgroundColor = .black
        return renderer
    }

    func updateUIView(_ uiView: RTCMTLVideoView, context: Context) {}
}
