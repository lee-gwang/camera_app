package com.example.cat_cam.webrtc

/** 뷰어 연결 요청 1건 (카메라 쪽에서 받는 것). */
data class ViewerOffer(val viewerId: String, val viewerName: String, val sdp: String, val device: String = "")

/** 카메라의 응답: 영상 answer 또는 거절. */
sealed class CameraReply {
    data class Answer(val sdp: String, val cameraName: String) : CameraReply()
    data class Rejected(val code: String) : CameraReply()
}

/** 뷰어가 받은 answer + 카메라가 알려준 지금 카메라 이름. */
data class ExchangeResult(val answer: String, val cameraName: String?)

/** 거절 사유 코드 (docs/PROTOCOL.md "보는 사람 제한"). */
object RejectCode {
    const val FULL = "full"
    const val REMOVED = "removed"

    fun message(code: String): String = when (code) {
        FULL -> "이 카메라는 이미 3명이 보고 있어요. 카메라 폰에서 보는 사람을 내보낸 뒤 다시 시도해 주세요."
        REMOVED -> "카메라 폰에서 내보낸 기기예요. 다시 보려면 카메라에서 '새 QR'을 만든 뒤 찍어주세요."
        else -> "카메라가 연결을 거절했어요 ($code)"
    }
}

/** 카메라가 이 뷰어를 거절했다 (보는 사람 3명 꽉 참, 내보냄 등). */
class ViewerRejectedException(val code: String) : Exception(RejectCode.message(code))
