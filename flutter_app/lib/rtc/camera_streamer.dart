import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../memories/memory_store.dart';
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
  final _videoPeers = <String>{};
  final _dataChannels = <String, RTCDataChannel>{};
  bool _recordingClip = false;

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
    for (final entry in _peers.entries) {
      if (!_videoPeers.contains(entry.key)) continue;
      for (final sender in await entry.value.getSenders()) {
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
  /// offer에 `m=video`가 없으면 영상 트랙 없이 DataChannel 전용(PC 백그라운드 대기)으로 연결한다.
  Future<String> answer(String viewerId, String offerSdp) async {
    final wantsVideo = offerSdp.contains('m=video');
    final stream = _stream;
    if (wantsVideo && stream == null) throw StateError('카메라가 아직 안 켜졌어요');
    _dataChannels.remove(viewerId)?.close();
    _videoPeers.remove(viewerId);
    await _peers.remove(viewerId)?.close();

    final pc = await createPeerConnection(Rtc.config);
    _peers[viewerId] = pc;
    if (wantsVideo) _videoPeers.add(viewerId);

    pc.onDataChannel = (dc) {
      if (!identical(_peers[viewerId], pc)) {
        dc.close();
        return;
      }
      _dataChannels[viewerId] = dc;
      dc.onMessage = (msg) {
        if (!msg.isBinary) {
          unawaited(_handleDataChannelMessage(dc, msg.text));
        }
      };
      dc.onDataChannelState = (state) {
        if (state == RTCDataChannelState.RTCDataChannelClosed && identical(_dataChannels[viewerId], dc)) {
          _dataChannels.remove(viewerId);
        }
      };
    };

    final gathered = Rtc.watchGathering(pc);
    pc.onTrack = (event) {
      if (!identical(_peers[viewerId], pc)) return;
      if (event.track.kind == 'audio') {
        unawaited(Rtc.useSpeakerForTalk());
      }
    };
    pc.onConnectionState = (state) {
      // 이미 다른 연결로 바뀐 뷰어의 옛 연결 소식은 무시.
      if (!identical(_peers[viewerId], pc)) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected && wantsVideo) {
        // 들어오는 목소리는 큰 스피커로 (iOS는 이때 오디오 세션을 잡는다 → 마이크 권한을 처음 물을 수 있다).
        Rtc.useSpeakerForTalk();
      }
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _dataChannels.remove(viewerId);
      }
      onPeerState?.call(viewerId, state);
    };
    if (wantsVideo && stream != null) {
      await pc.addTrack(stream.getVideoTracks().first, stream);
    }

    await pc.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));
    await pc.setLocalDescription(await pc.createAnswer());
    return Rtc.localSdpAfterGathering(pc, gathered);
  }

  /// 열려 있는 모든 DataChannel(PC 백그라운드 대기 등)로 AI 행동 변화 JSON을 즉시 전송한다.
  void broadcastAiEvent({
    required bool detected,
    required String mode,
    String summary = '',
    required String cameraName,
    required int atMs,
  }) {
    if (_dataChannels.isEmpty) return;
    final payload = jsonEncode({
      'type': 'ai',
      'detected': detected,
      'mode': detected ? mode : 'none',
      'summary': detected ? summary : '',
      'cameraName': cameraName,
      'at': atMs,
    });
    for (final dc in List<RTCDataChannel>.of(_dataChannels.values)) {
      if (dc.state == RTCDataChannelState.RTCDataChannelOpen) {
        try {
          dc.send(RTCDataChannelMessage(payload));
        } catch (e) {
          debugPrint('CameraStreamer.broadcastAiEvent failed: $e');
        }
      }
    }
  }

  /// 이벤트 발생 시 현재 WebRTC 영상 트랙에서 짧은 MP4 클립(기본 10초)을 공기계 로컬에 녹화한다.
  Future<File?> recordEventClip(
    File targetFile, {
    Duration duration = const Duration(seconds: 10),
  }) async {
    final track = _stream?.getVideoTracks().firstOrNull;
    if (track == null || _recordingClip) return null;
    _recordingClip = true;
    final recorder = MediaRecorder();
    try {
      await recorder.start(targetFile.path, videoTrack: track);
      await Future<void>.delayed(duration);
      await recorder.stop();
      if (await targetFile.exists() && await targetFile.length() > 1024) {
        return targetFile;
      }
      return null;
    } catch (e) {
      debugPrint('CameraStreamer.recordEventClip failed: $e');
      try {
        await recorder.stop();
      } catch (_) {}
      return null;
    } finally {
      _recordingClip = false;
    }
  }

  /// 뷰어가 DataChannel로 목록(`clip_list`) 또는 특정 클립 다운로드(`clip_get`)를 요청하면 공기계 로컬에서 P2P 응답한다.
  Future<void> _handleDataChannelMessage(RTCDataChannel dc, String raw) async {
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return;
      final type = map['type'] as String?;
      if (type == 'clip_list') {
        final days = await MemoryStore.instance.readRecentCameraClipsJson();
        if (dc.state == RTCDataChannelState.RTCDataChannelOpen) {
          dc.send(RTCDataChannelMessage(jsonEncode({
            'type': 'clip_list_res',
            'days': days,
          })));
        }
        return;
      }
      if (type == 'clip_delete') {
        final id = (map['id'] as String?) ?? '';
        final day = (map['day'] as String?) ?? '';
        final ok = await MemoryStore.instance.deleteCameraClip(day, id);
        if (dc.state == RTCDataChannelState.RTCDataChannelOpen) {
          dc.send(RTCDataChannelMessage(jsonEncode({
            'type': 'clip_delete_res',
            'id': id,
            'ok': ok,
          })));
        }
        return;
      }
      if (type != 'clip_get') return;
      final id = (map['id'] as String?) ?? '';
      final day = (map['day'] as String?) ?? '';
      if (id.isEmpty || day.isEmpty || !MemoryStore.isWithinDownloadWindow(day)) {
        dc.send(RTCDataChannelMessage(jsonEncode({
          'type': 'clip_error',
          'message': '다운로드 가능 기간(3일)이 지난 영상이에요',
        })));
        return;
      }
      final file = await MemoryStore.instance.cameraClipFile(day, id);
      if (!await file.exists()) {
        dc.send(RTCDataChannelMessage(jsonEncode({
          'type': 'clip_error',
          'message': '카메라에 저장된 영상 파일이 없어요',
        })));
        return;
      }
      final bytes = await file.readAsBytes();
      dc.send(RTCDataChannelMessage(jsonEncode({
        'type': 'clip_meta',
        'id': id,
        'size': bytes.length,
      })));
      const chunkSize = 12 * 1024;
      for (var off = 0; off < bytes.length; off += chunkSize) {
        if (dc.state != RTCDataChannelState.RTCDataChannelOpen) return;
        final end = (off + chunkSize < bytes.length) ? off + chunkSize : bytes.length;
        final slice = bytes.sublist(off, end);
        dc.send(RTCDataChannelMessage(jsonEncode({
          'type': 'clip_chunk',
          'data': base64Encode(slice),
        })));
        await Future<void>.delayed(const Duration(milliseconds: 8));
      }
      if (dc.state == RTCDataChannelState.RTCDataChannelOpen) {
        dc.send(RTCDataChannelMessage(jsonEncode({'type': 'clip_done', 'id': id})));
      }
    } catch (e) {
      debugPrint('CameraStreamer._handleDataChannelMessage failed: $e');
    }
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

  /// 뷰어 1명 연결 끊기 (내보내기 — 일반 영상 연결 및 `-dc` 데이터 채널 연결 모두 종료).
  Future<void> disconnect(String viewerId) async {
    final targets = [viewerId, '$viewerId-dc'];
    for (final id in targets) {
      _dataChannels.remove(id)?.close();
      _videoPeers.remove(id);
      await _peers.remove(id)?.close();
      onPeerState?.call(id, RTCPeerConnectionState.RTCPeerConnectionStateClosed);
    }
  }

  /// 모든 뷰어 연결 끊기 ("새 QR").
  Future<void> disconnectAll() async {
    for (final dc in _dataChannels.values) {
      dc.close();
    }
    _dataChannels.clear();
    _videoPeers.clear();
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
