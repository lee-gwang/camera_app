import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../native/native_bridge.dart';
import '../pairing/pair_info.dart';
import 'cloud_signaling.dart';
import 'rtc.dart';
import 'signaling.dart';

/// 연결 경로 + 받은 바이트 수 (사용량 기록용).
class LinkStats {
  const LinkStats(this.route, this.bytesReceived);
  final String route;
  final int bytesReceived;

  static const direct = 'direct';
  static const stun = 'stun';
  static const turn = 'turn';
}

/// 뷰어 폰 쪽: 카메라 폰에 offer를 보내고, 받은 영상을 [renderer]에 그린다.
/// Firebase를 쓸 수 있으면 Firestore(외부망)로, 아니면 같은 와이파이로 카메라 IP에 직접 보낸다.
class ViewerClient {
  ViewerClient(this.renderer);

  final RTCVideoRenderer renderer;
  RTCPeerConnection? _peer;
  RTCRtpTransceiver? _micTx;
  MediaStream? _mic;

  /// 카메라에 연결한다. 카메라가 알려준 지금 카메라 이름을 돌려준다 (모르면 null).
  Future<String?> connect({
    required PairInfo camera,
    required String viewerId,
    required String viewerName,
    required void Function(RTCPeerConnectionState) onState,
  }) async {
    await close();
    final pc = await createPeerConnection(Rtc.config);
    _peer = pc;
    NativeBridge.setRtcAudioInUse(true);
    final gathered = Rtc.watchGathering(pc);
    pc.onTrack = (event) async {
      if (event.track.kind != 'video') return;
      if (event.streams.isNotEmpty) {
        renderer.srcObject = event.streams.first;
      } else {
        final s = await createLocalMediaStream('cat_cam');
        await s.addTrack(event.track);
        renderer.srcObject = s;
      }
    };
    pc.onConnectionState = (s) {
      if (identical(_peer, pc)) onState(s);
    };

    // 순서 고정 (PROTOCOL 5): ① 영상 받기 전용 ② 말하기용 오디오 보내기 전용.
    await pc.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    // 마이크는 연결할 때 협상만 해 두고 트랙은 비워 둔다. "누르고 말하기"를 누르는 동안만
    // 마이크를 열어 끼운다 → 평소엔 마이크 사용 표시가 안 뜨고, 권한 팝업도 처음 누를 때만 뜬다.
    _micTx = await pc.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendOnly),
    );

    await pc.setLocalDescription(await pc.createOffer());
    final offer = await Rtc.localSdpAfterGathering(pc, gathered);
    final device = await Rtc.deviceName();
    final ExchangeResult result;
    if (CloudSignaling.isAvailable) {
      result = await CloudSignaling.exchange(
        info: camera,
        viewerId: viewerId,
        viewerName: viewerName,
        offer: offer,
        device: device,
      );
    } else {
      if (camera.host.trim().isEmpty) throw StateError('카메라 IP가 없어요. Firebase 설정이 필요해요.');
      result = await _postOffer(camera, viewerId, viewerName, device, offer);
    }
    if (!identical(_peer, pc)) throw StateError('closed');
    await pc.setRemoteDescription(RTCSessionDescription(result.answer, 'answer'));
    return result.cameraName;
  }

  /// "누르고 말하기": 누르는 동안 true. 마이크 권한은 화면에서 먼저 받는다.
  /// 마이크를 여는 중에 버튼을 떼도 마이크가 켜진 채 남지 않게, 원하는 상태를 따로 들고 있는다.
  bool _wantTalk = false;
  bool _micBusy = false;

  Future<void> setTalking(bool on) async {
    _wantTalk = on;
    if (_micBusy) return; // 진행 중인 작업이 끝나면 _wantTalk를 다시 보고 맞춘다.
    _micBusy = true;
    try {
      while (true) {
        final tx = _micTx;
        if (_wantTalk && _mic == null && tx != null) {
          final mic = await navigator.mediaDevices.getUserMedia({
            'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
            'video': false,
          });
          _mic = mic;
          if (identical(_micTx, tx)) await tx.sender.replaceTrack(mic.getAudioTracks().first);
        } else if ((!_wantTalk || tx == null) && _mic != null) {
          final mic = _mic!;
          _mic = null;
          try {
            await tx?.sender.replaceTrack(null);
          } catch (_) {}
          for (final t in mic.getTracks()) {
            await t.stop();
          }
          await mic.dispose();
        } else {
          break;
        }
      }
    } finally {
      _micBusy = false;
    }
  }

  Future<void> close() async {
    final pc = _peer;
    _peer = null;
    _micTx = null;
    await setTalking(false);
    renderer.srcObject = null;
    if (pc != null) {
      await pc.close();
      NativeBridge.setRtcAudioInUse(false);
    }
  }

  /// 지금 쓰고 있는 연결 경로와 지금까지 받은 바이트. 연결 전이면 null.
  /// 경로: 양쪽 후보 중 relay가 있으면 turn, srflx/prflx가 있으면 stun, 둘 다 host면 direct.
  Future<LinkStats?> linkStats() async {
    final pc = _peer;
    if (pc == null) return null;
    final reports = await pc.getStats();
    final byId = {for (final r in reports) r.id: r};
    StatsReport? pair;
    final pairId = reports.where((r) => r.type == 'transport').firstOrNull?.values['selectedCandidatePairId'];
    if (pairId is String) pair = byId[pairId];
    pair ??= reports
        .where((r) =>
            r.type == 'candidate-pair' && r.values['state'] == 'succeeded' && '${r.values['nominated']}' == 'true')
        .firstOrNull;
    if (pair == null) return null;
    final types = [
      for (final k in ['localCandidateId', 'remoteCandidateId'])
        if (byId[pair.values[k]]?.values['candidateType'] case final String t) t,
    ];
    final route = types.contains('relay')
        ? LinkStats.turn
        : (types.contains('srflx') || types.contains('prflx'))
            ? LinkStats.stun
            : LinkStats.direct;
    final bytes = pair.values['bytesReceived'];
    return LinkStats(route, bytes is num ? bytes.toInt() : int.tryParse('$bytes') ?? 0);
  }

  Future<ExchangeResult> _postOffer(
    PairInfo camera,
    String viewerId,
    String viewerName,
    String device,
    String offer,
  ) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client.postUrl(Uri.parse('http://${camera.host}:${Rtc.signalingPort}/offer'));
      req.headers
        ..contentType = ContentType('text', 'plain', charset: 'utf-8')
        ..set('X-CatCam-Key', camera.key)
        ..set('X-CatCam-Viewer', viewerId)
        ..set('X-CatCam-Name', Uri.encodeQueryComponent(viewerName))
        ..set('X-CatCam-Device', Uri.encodeQueryComponent(device));
      req.add(utf8.encode(offer));
      final res = await req.close().timeout(const Duration(seconds: 10));
      final body = await utf8.decoder.bind(res).join().timeout(const Duration(seconds: 10));
      if (res.statusCode == 401) throw UnauthorizedException(body);
      if (res.statusCode == 403) {
        throw ViewerRejectedException(res.headers.value('x-catcam-error') ?? RejectCode.full);
      }
      if (res.statusCode != 200) throw StateError(body.isEmpty ? '카메라 응답 오류 ${res.statusCode}' : body);
      final name = res.headers.value('x-catcam-camera-name');
      String? decoded;
      if (name != null) {
        try {
          decoded = Uri.decodeQueryComponent(name);
        } catch (_) {}
      }
      return ExchangeResult(body, decoded);
    } finally {
      client.close(force: true);
    }
  }
}
