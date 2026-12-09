/// 뷰어 연결 요청 1건 (카메라 쪽에서 받는 것).
class ViewerOffer {
  const ViewerOffer(this.viewerId, this.viewerName, this.sdp, [this.device = '']);
  final String viewerId;
  final String viewerName;
  final String sdp;
  final String device;
}

/// 카메라의 응답: 영상 answer 또는 거절.
sealed class CameraReply {
  const CameraReply();
}

class AnswerReply extends CameraReply {
  const AnswerReply(this.sdp, this.cameraName);
  final String sdp;
  final String cameraName;
}

class RejectedReply extends CameraReply {
  const RejectedReply(this.code);
  final String code;
}

typedef OfferHandler = Future<CameraReply> Function(ViewerOffer offer);

/// 뷰어가 받은 answer + 카메라가 알려준 지금 카메라 이름.
class ExchangeResult {
  const ExchangeResult(this.answer, this.cameraName);
  final String answer;
  final String? cameraName;
}

/// 거절 사유 코드 (docs/PROTOCOL.md "보는 사람 제한").
abstract final class RejectCode {
  static const full = 'full';
  static const removed = 'removed';

  static String message(String code) => switch (code) {
        full => '이 카메라는 이미 3명이 보고 있어요. 카메라 폰에서 보는 사람을 내보낸 뒤 다시 시도해 주세요.',
        removed => "카메라 폰에서 내보낸 기기예요. 다시 보려면 카메라에서 '새 QR'을 만든 뒤 찍어주세요.",
        _ => '카메라가 연결을 거절했어요 ($code)',
      };
}

/// 카메라가 이 뷰어를 거절했다 (보는 사람 3명 꽉 참, 내보냄 등).
class ViewerRejectedException implements Exception {
  const ViewerRejectedException(this.code);
  final String code;
  @override
  String toString() => RejectCode.message(code);
}

class CameraOfflineException implements Exception {
  const CameraOfflineException();
  @override
  String toString() => '카메라가 응답이 없어요. 카메라 폰에서 냥캠 앱이 켜져 있는지 확인해 주세요.';
}

/// 같은 와이파이 모드에서 비밀키가 틀렸다 (401).
class UnauthorizedException implements Exception {
  const UnauthorizedException(this.message);
  final String message;
  @override
  String toString() => message;
}
