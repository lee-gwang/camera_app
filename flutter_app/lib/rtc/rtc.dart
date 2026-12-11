import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../native/native_bridge.dart';

/// 카메라·뷰어가 같이 쓰는 WebRTC 설정 (docs/PROTOCOL.md 4·5).
abstract final class Rtc {
  /// 같은 와이파이에서 카메라 폰이 신호(offer/answer)를 받는 포트.
  static const signalingPort = 8787;

  /// 공개 STUN: 밖에서도 공인 IP 후보를 만들어 직접(P2P) 연결을 시도한다. Cloudflare 기본, 구글 예비.
  static const _stunUrls = ['stun:stun.cloudflare.com:3478', 'stun:stun.l.google.com:19302'];

  /// TURN 서버 자리 (나중에 따로 테스트). 직접 연결이 안 되는 망(일부 LTE·회사 와이파이)에서 중계용.
  /// 예: {'urls': 'turn:turn.example.com:3478', 'username': '...', 'credential': '...'}
  static const List<Map<String, String>> _turnServers = [];

  static Map<String, dynamic> get config => {
        'iceServers': [
          for (final u in _stunUrls) {'urls': u},
          ..._turnServers,
        ],
        'sdpSemantics': 'unified-plan',
      };

  static bool _initialized = false;

  /// 앱 시작 때 한 번. 안드로이드는 받은 소리를 통화 수화기가 아니라 미디어 스피커로 크게 튼다
  /// (미디어 볼륨을 따른다). iOS 오디오 설정은 [useSpeakerForTalk].
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    if (Platform.isAndroid) {
      await WebRTC.initialize(options: {
        'androidAudioConfiguration': AndroidAudioConfiguration.media.toMap(),
      });
    }
  }

  /// 카메라 폰: 보는 사람 목소리를 큰 스피커로. iOS는 playAndRecord + voiceChat + defaultToSpeaker + mixWithOthers.
  static Future<void> useSpeakerForTalk() async {
    if (Platform.isIOS) {
      await Helper.setAppleAudioConfiguration(AppleAudioConfiguration(
        appleAudioCategory: AppleAudioCategory.playAndRecord,
        appleAudioCategoryOptions: {
          AppleAudioCategoryOption.defaultToSpeaker,
          AppleAudioCategoryOption.mixWithOthers,
          AppleAudioCategoryOption.allowBluetooth,
        },
        appleAudioMode: AppleAudioMode.voiceChat,
      ));
    }
    try {
      await Helper.setSpeakerphoneOn(true);
    } catch (_) {}
    if (Platform.isAndroid) {
      await NativeBridge.forceSpeakerphone(true);
    }
  }

  /// ICE 후보 수집이 끝날 때까지(최대 3초) 기다린 뒤 SDP 원문을 돌려준다 (non-trickle).
  static Future<String> localSdpAfterGathering(RTCPeerConnection pc, Completer<void> gathered) async {
    await gathered.future.timeout(const Duration(seconds: 3), onTimeout: () {});
    final desc = await pc.getLocalDescription();
    final sdp = desc?.sdp;
    if (sdp == null || sdp.isEmpty) throw StateError('SDP를 못 만들었어요');
    return sdp;
  }

  /// [pc.onIceGatheringState]에 연결해 쓰는 완료 신호.
  static Completer<void> watchGathering(RTCPeerConnection pc) {
    final c = Completer<void>();
    pc.onIceGatheringState = (state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete && !c.isCompleted) c.complete();
    };
    return c;
  }

  static String? _deviceName;

  /// 이 폰의 기기 이름 (예: "Samsung SM-S921N", "iPhone15,2"). 카메라 폰의 보는 사람 목록에 보인다.
  static Future<String> deviceName() async {
    if (_deviceName != null) return _deviceName!;
    var name = '';
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        final maker = a.manufacturer.isEmpty ? '' : a.manufacturer[0].toUpperCase() + a.manufacturer.substring(1);
        name = a.model.toLowerCase().startsWith(maker.toLowerCase()) ? a.model : '$maker ${a.model}';
      } else if (Platform.isIOS) {
        name = (await info.iosInfo).utsname.machine;
      }
    } catch (_) {}
    name = name.trim();
    return _deviceName = name.length > 40 ? name.substring(0, 40) : name;
  }

  /// 와이파이 내부 IPv4 주소 (예: 192.168.0.12). 뷰어가 이 주소로 접속한다.
  static Future<String?> localIpv4() async {
    final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    bool wifi(NetworkInterface i) => i.name.startsWith('wlan') || i.name == 'en0';
    ifaces.sort((a, b) => (wifi(b) ? 1 : 0) - (wifi(a) ? 1 : 0));
    for (final i in ifaces) {
      for (final a in i.addresses) {
        if (!a.isLoopback && _isPrivate(a.address)) return a.address;
      }
    }
    return null;
  }

  static bool _isPrivate(String ip) {
    final p = ip.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.contains(null)) return false;
    final a = p[0]!, b = p[1]!;
    return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
  }
}
