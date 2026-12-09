package com.example.cat_cam.webrtc

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import org.webrtc.RendererCommon
import org.webrtc.SurfaceViewRenderer

/** WebRTC 영상을 그리는 렌더러. 화면이 사라지면 자동 해제된다. VideoSink로 그대로 넘기면 된다. */
@Composable
fun rememberVideoRenderer(mediaOverlay: Boolean = false): SurfaceViewRenderer {
    val context = LocalContext.current
    val renderer = remember {
        SurfaceViewRenderer(context).apply {
            init(Rtc.egl.eglBaseContext, null)
            setScalingType(RendererCommon.ScalingType.SCALE_ASPECT_FIT)
            setEnableHardwareScaler(true)
            // SurfaceView는 기본적으로 앱 화면 "뒤"에 그려져서 카드처럼 잘린(clip) 영역에선 가려진다.
            // 그럴 땐 앞으로 올린다. 대신 그 위에 Compose로 겹쳐 그린 건 안 보이게 된다.
            setZOrderMediaOverlay(mediaOverlay)
        }
    }
    DisposableEffect(renderer) { onDispose { renderer.release() } }
    return renderer
}

@Composable
fun VideoView(renderer: SurfaceViewRenderer, modifier: Modifier = Modifier) {
    AndroidView(factory = { renderer }, modifier = modifier)
}
