import Foundation

/// 뷰어 연결 요청 1건 (카메라 쪽에서 받는 것). 안드로이드 Signaling.kt와 같다.
struct ViewerOffer {
    let viewerId: String
    let viewerName: String
    let sdp: String
    /// 보는 사람 기기 이름 (예전 버전 앱이면 빈 값).
    var device: String = ""
}

/// 카메라의 응답: 영상 answer 또는 거절.
enum CameraReply {
    case answer(sdp: String, cameraName: String)
    case rejected(code: String)
}

/// 뷰어가 받은 answer + 카메라가 알려준 지금 카메라 이름.
struct ExchangeResult {
    let answer: String
    let cameraName: String?
}

/// 거절 사유 코드 (docs/PROTOCOL.md "보는 사람 제한").
enum RejectCode {
    static let full = "full"
    static let removed = "removed"

    static func message(_ code: String) -> String {
        switch code {
        case full: return "이 카메라는 이미 3명이 보고 있어요. 카메라 폰에서 보는 사람을 내보낸 뒤 다시 시도해 주세요."
        case removed: return "카메라 폰에서 내보낸 기기예요. 다시 보려면 카메라에서 '새 QR'을 만든 뒤 찍어주세요."
        default: return "카메라가 연결을 거절했어요 (\(code))"
        }
    }
}

/// 카메라가 이 뷰어를 거절했다 (보는 사람 3명 꽉 참, 내보냄 등).
struct ViewerRejectedError: LocalizedError {
    let code: String
    var errorDescription: String? { RejectCode.message(code) }
}
