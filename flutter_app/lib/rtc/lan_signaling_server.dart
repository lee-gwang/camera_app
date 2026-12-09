import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'rtc.dart';
import 'signaling.dart';

/// 카메라 폰 안에서 도는 아주 작은 HTTP 서버 (같은 와이파이 전용, docs/PROTOCOL.md 2).
///
/// 뷰어가 `POST /offer` 로 SDP offer를 보내면 [onOffer]가 만든 answer를 그대로 돌려준다.
/// QR로 받은 비밀키를 `X-CatCam-Key` 헤더로 같이 보내야 한다 (같은 와이파이의 다른 기기 차단).
/// Firebase를 못 쓸 때만 연다.
class LanSignalingServer {
  LanSignalingServer({required this.authorize, required this.onOffer});

  /// 뷰어가 보낸 연동 비밀키(X-CatCam-Key 헤더)가 맞는지. 틀리면 401.
  final bool Function(String? key) authorize;
  final OfferHandler onOffer;
  HttpServer? _server;

  Future<void> start() async {
    try {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, Rtc.signalingPort, shared: true);
      _server = server;
      server.listen(_handle, onError: (Object e) => debugPrint('LanSignaling: $e'));
    } catch (e) {
      debugPrint('LanSignaling start failed: $e');
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  static String _decode(String? v) {
    if (v == null) return '';
    try {
      return Uri.decodeQueryComponent(v);
    } catch (_) {
      return '';
    }
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    var status = HttpStatus.ok;
    String body;
    try {
      final offerSdp = await utf8.decoder.bind(req).join();
      final viewerId = req.headers.value('x-catcam-viewer') ?? '';
      if (req.method != 'POST' || req.uri.path != '/offer') {
        status = HttpStatus.notFound;
        body = 'not found';
      } else if (!authorize(req.headers.value('x-catcam-key'))) {
        status = HttpStatus.unauthorized;
        body = '연동되지 않은 기기예요. QR을 다시 스캔해 주세요.';
      } else if (viewerId.trim().isEmpty) {
        status = HttpStatus.badRequest;
        body = '앱을 최신 버전으로 업데이트해 주세요.';
      } else {
        final reply = await onOffer(ViewerOffer(
          viewerId,
          _decode(req.headers.value('x-catcam-name')),
          offerSdp,
          _decode(req.headers.value('x-catcam-device')),
        ));
        switch (reply) {
          case AnswerReply(:final sdp, :final cameraName):
            res.headers.set('X-CatCam-Camera-Name', Uri.encodeQueryComponent(cameraName));
            body = sdp;
          case RejectedReply(:final code):
            status = HttpStatus.forbidden;
            res.headers.set('X-CatCam-Error', code);
            body = RejectCode.message(code);
        }
      }
    } catch (e) {
      debugPrint('LanSignaling offer failed: $e');
      status = HttpStatus.internalServerError;
      body = '$e';
    }
    final bytes = utf8.encode(body);
    res
      ..statusCode = status
      ..headers.contentType = ContentType('text', 'plain', charset: 'utf-8')
      ..headers.contentLength = bytes.length
      ..persistentConnection = false
      ..add(bytes);
    await res.close();
  }
}
