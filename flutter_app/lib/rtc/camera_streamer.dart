import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'rtc.dart';

/// 카메라 폰 쪽: 후면 카메라를 WebRTC 영상 트랙으로 만들고, 뷰어가 offer를 보내면 그 뷰어에게 영상을 보낸다.
/// 보는 사람 여러 명(최대 3명)에게 같은 영상 트랙을 동시에 보낸다 (docs/PROTOCOL.md 5).
///
/// 말하기: 뷰어가 보낸 마이크 소리는 WebRTC가 받아서 바로 스피커로 튼다 (여러 명이면 섞어서).
/// 카메라는 소리를 보내지 않는다 → answer의 오디오는 받기 전용(recvonly)이 된다.
class CameraStreamer {
  CameraStreamer(this.preview);

  /// 카메라 화면의 미리보기.
  final RTCVideoRenderer preview;

  MediaStream? _stream;

  /// 뷰어ID → 연결 (인원 제한은 PairingStore.admit이 먼저 걸러준다).
  final _peers = <String, RTCPeerConnection>{};

  /// 뷰어별 연결 상태가 바뀔 때.
  void Function(String viewerId, RTCPeerConnectionState state)? onPeerState;

  /// 로컬 카메라 비디오 트랙이 켜지거나 꺼질 때 (온디바이스 AI 감지기 연결용).
  void Function(String? trackId)? onVideoTrackChanged;

  bool get capturing => _stream != null;

  String? get videoTrackId => _stream?.getVideoTracks().firstOrNull?.id;

  /// 카메라를 켠다. 화면이 다시 보일 때도 부른다: 백그라운드에선 OS가 카메라를 막아서
  /// 끄고 다시 켜야 한다. 이미 연결된 뷰어는 새 트랙으로 바꿔 끼워서 끊기지 않는다.
  Future<void> startCapture() async {
    if (_stream != null) return;
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': false,
      'video': {
        'facingMode': 'environment',
        'width': {'ideal': 1280},
        'height': {'ideal': 720},
        'frameRate': {'ideal': 30},
      },
    });
    _stream = stream;
    preview.srcObject = stream;
    final track = stream.getVideoTracks().first;
    onVideoTrackChanged?.call(track.id);
    for (final pc in _peers.values) {
      for (final sender in await pc.getSenders()) {
        if (sender.track?.kind == 'video' || sender.track == null) {
          await sender.replaceTrack(track);
        }
      }
    }
  }

  Future<void> pauseCapture() async {
    final s = _stream;
    if (s == null) return;
    _stream = null;
    preview.srcObject = null;
    onVideoTrackChanged?.call(null);
    for (final t in s.getTracks()) {
      await t.stop();
    }
    await s.dispose();
  }

  /// 뷰어 [viewerId]의 offer SDP를 받아 answer SDP(ICE 후보 포함)를 돌려준다.
  /// 같은 뷰어가 다시 붙으면 그 뷰어의 예전 연결만 끊는다 (다른 뷰어는 그대로).
  Future<String> answer(String viewerId, String offerSdp) async {
    final stream = _stream;
    if (stream == null) throw StateError('카메라가 아직 안 켜졌어요');
    await _peers.remove(viewerId)?.close();

    final pc = await createPeerConnection(Rtc.config);
    _peers[viewerId] = pc;
    final gathered = Rtc.watchGathering(pc);
    pc.onConnectionState = (state) {
      // 이미 다른 연결로 바뀐 뷰어의 옛 연결 소식은 무시.
      if (!identical(_peers[viewerId], pc)) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        // 들어오는 목소리는 큰 스피커로 (iOS는 이때 오디오 세션을 잡는다 → 마이크 권한을 처음 물을 수 있다).
        Rtc.useSpeakerForTalk();
      }
      onPeerState?.call(viewerId, state);
    };
    await pc.addTrack(stream.getVideoTracks().first, stream);

    await pc.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));
    await pc.setLocalDescription(await pc.createAnswer());
    return Rtc.localSdpAfterGathering(pc, gathered);
  }

  /// 지금 말하고 있는 보는 사람들 (받는 소리 크기가 [threshold]보다 큰 뷰어ID).
  Future<Set<String>> talkingViewers({double threshold = 0.02}) async {
    final out = <String>{};
    for (final e in Map.of(_peers).entries) {
      try {
        final reports = await e.value.getStats().timeout(const Duration(seconds: 1));
        for (final r in reports) {
          if (r.type == 'inbound-rtp' && r.values['kind'] == 'audio') {
            final level = r.values['audioLevel'];
            final v = level is num ? level.toDouble() : double.tryParse('$level') ?? 0;
            if (v > threshold) out.add(e.key);
          }
        }
      } catch (err) {
        debugPrint('talkingViewers: $err');
      }
    }
    return out;
  }

  /// 뷰어 1명 연결 끊기 (내보내기).
  Future<void> disconnect(String viewerId) async {
    await _peers.remove(viewerId)?.close();
    onPeerState?.call(viewerId, RTCPeerConnectionState.RTCPeerConnectionStateClosed);
  }

  /// 모든 뷰어 연결 끊기 ("새 QR").
  Future<void> disconnectAll() async {
    final all = _peers.values.toList();
    _peers.clear();
    for (final pc in all) {
      await pc.close();
    }
  }

  Future<void> stop() async {
    await disconnectAll();
    await pauseCapture();
  }
}
