package com.example.cat_cam.webrtc

import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import java.io.InputStream
import java.net.ServerSocket
import java.net.Socket
import java.net.URLDecoder
import java.net.URLEncoder

/**
 * 카메라 폰 안에서 도는 아주 작은 HTTP 서버 (같은 와이파이 전용, 2단계 임시).
 *
 * 뷰어가 `POST /offer` 로 SDP offer를 보내면 [onOffer]가 만든 answer를 그대로 돌려준다.
 * QR로 받은 비밀키를 `X-CatCam-Key` 헤더로 같이 보내야 한다 (같은 와이파이의 다른 기기 차단).
 * 보는 사람 구분용으로 `X-CatCam-Viewer`(뷰어ID), `X-CatCam-Name`(별명, URL 인코딩)도 보낸다.
 * ICE 후보는 SDP에 다 담아서 한 번에 주고받는다(non-trickle) — 그래서 요청 한 번이면 연결된다.
 * 4단계에서 외부망 시그널링 서버(Cloudflare 등)로 바뀐다.
 */
class LanSignalingServer(
    private val port: Int = Rtc.SIGNALING_PORT,
    /** 뷰어가 보낸 연동 비밀키(X-CatCam-Key 헤더)가 맞는지. 틀리면 401. */
    private val authorize: (String?) -> Boolean,
    private val onOffer: suspend (ViewerOffer) -> CameraReply,
) {
    private var server: ServerSocket? = null
    private var job: Job? = null

    fun start(scope: CoroutineScope) {
        job = scope.launch(Dispatchers.IO) {
            runCatching {
                ServerSocket(port).use { ss ->
                    server = ss
                    while (isActive) {
                        val socket = ss.accept()
                        launch { handle(socket) }
                    }
                }
            }.onFailure { if (isActive) Log.w(TAG, "signaling server stopped", it) }
        }
    }

    fun stop() {
        runCatching { server?.close() }
        job?.cancel()
    }

    private fun handle(socket: Socket) = socket.use {
        val input = it.getInputStream()
        val requestLine = input.readHttpLine()
        var length = 0
        var key: String? = null
        var viewerId = ""
        var viewerName = ""
        var device = ""
        while (true) {
            val header = input.readHttpLine()
            if (header.isEmpty()) break
            val value = header.substringAfter(':').trim()
            when {
                header.startsWith("Content-Length:", ignoreCase = true) -> length = value.toInt()
                header.startsWith("X-CatCam-Key:", ignoreCase = true) -> key = value
                header.startsWith("X-CatCam-Viewer:", ignoreCase = true) -> viewerId = value
                header.startsWith("X-CatCam-Name:", ignoreCase = true) ->
                    viewerName = runCatching { URLDecoder.decode(value, "UTF-8") }.getOrDefault("")
                header.startsWith("X-CatCam-Device:", ignoreCase = true) ->
                    device = runCatching { URLDecoder.decode(value, "UTF-8") }.getOrDefault("")
            }
        }
        val body = ByteArray(length)
        var read = 0
        while (read < length) {
            val n = input.read(body, read, length - read)
            if (n < 0) break
            read += n
        }

        var extraHeader = ""
        val (status, response) = if (!requestLine.startsWith("POST /offer")) {
            "404 Not Found" to "not found"
        } else if (!authorize(key)) {
            "401 Unauthorized" to "연동되지 않은 기기예요. QR을 다시 스캔해 주세요."
        } else if (viewerId.isBlank()) {
            "400 Bad Request" to "앱을 최신 버전으로 업데이트해 주세요."
        } else {
            runCatching {
                val offer = ViewerOffer(viewerId, viewerName, String(body, Charsets.UTF_8), device)
                when (val reply = runBlocking { onOffer(offer) }) {
                    is CameraReply.Answer -> {
                        extraHeader = "X-CatCam-Camera-Name: ${URLEncoder.encode(reply.cameraName, "UTF-8")}\r\n"
                        "200 OK" to reply.sdp
                    }
                    is CameraReply.Rejected -> {
                        extraHeader = "X-CatCam-Error: ${reply.code}\r\n"
                        "403 Forbidden" to RejectCode.message(reply.code)
                    }
                }
            }.getOrElse { e -> Log.w(TAG, "offer failed", e); "500 Internal Server Error" to (e.message ?: "error") }
        }
        val bytes = response.toByteArray(Charsets.UTF_8)
        it.getOutputStream().apply {
            write(
                ("HTTP/1.1 $status\r\nContent-Type: text/plain; charset=utf-8\r\n" + extraHeader +
                    "Content-Length: ${bytes.size}\r\nConnection: close\r\n\r\n").toByteArray(),
            )
            write(bytes)
            flush()
        }
    }

    private fun InputStream.readHttpLine(): String {
        val sb = StringBuilder()
        while (true) {
            val c = read()
            if (c < 0 || c == '\n'.code) break
            if (c != '\r'.code) sb.append(c.toChar())
        }
        return sb.toString()
    }

    private companion object { const val TAG = "LanSignaling" }
}
