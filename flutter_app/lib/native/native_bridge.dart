import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 위젯·잠금화면·떠다니는 고양이처럼 Flutter로 못 만드는 기능을 부르는 통로.
/// 안드로이드: android/app/src/main/kotlin/.../NativeBridge.kt, iOS: ios/Runner/NativeBridge.swift.
abstract final class NativeBridge {
  static const _ch = MethodChannel('catcam/native');
  static const _petDetectionEvents = EventChannel('catcam/pet_detection');
  static Stream<PetDetectionEvent>? _petStream;

  static Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _ch.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('NativeBridge.$method failed: $e');
      return null;
    }
  }

  // ---- 공통 ----

  /// WebRTC가 오디오를 쓰는 중인지 (iOS: 무음 재생이 오디오 설정을 덮어쓰지 않게).
  static void setRtcAudioInUse(bool inUse) {
    if (Platform.isIOS) _call<void>('setRtcAudioInUse', inUse);
  }

  /// 반려동물 지금 상태(산책 중 등)를 위젯·오버레이에 보낸다: (문구, 시작 시각 밀리초, 누가 시작했는지, 상태 종류). null이면 지움.
  static void setPetStatus((String, int, String, String)? s) {
    _call<void>('setPetStatus', s == null ? null : {'text': s.$1, 'since': s.$2, 'by': s.$3, 'kind': s.$4});
  }

  /// 치즈 애니메이션 동작 모드(play / sleep / walk / hospital)를 직접 바꾼다.
  static Future<void> setAnimMode(String mode) => _call<void>('setAnimMode', mode);

  /// 고양이 스킨(classic / nanobanana)을 위젯·오버레이·Live Activity에 반영한다.
  static Future<void> setCatSkin(String skin) => _call<void>('setCatSkin', skin);

  /// 코드 벡터 고양이 품종(cheese_tabby .. sphynx)을 위젯·오버레이·Live Activity에 반영한다.
  static Future<void> setCatBreed(String breedId) => _call<void>('setCatBreed', breedId);

  /// 현재 기기가 보는 폰(viewer)인지 여부를 네이티브(플로팅·위젯·알림·Live Activity·PIP)에 알린다.
  static Future<void> setViewerMode(bool isViewer) => _call<void>('setViewerMode', isViewer);

  /// 개발자 AI 모드 켜기/끄기 (켜면 카메라 AI 인식 시에만 해당 동작, 미감지 시 산책 기본값).
  static Future<void> setAiDeveloperMode(bool on) => _call<void>('setAiDeveloperMode', on);

  /// 실시간 AI 감지 상태(감지 여부·동작)를 네이티브 오버레이/위젯/알림에 보낸다.
  static Future<void> updateAiDetection({required bool detected, required String mode}) =>
      _call<void>('updateAiDetection', {'detected': detected, 'mode': mode});

  // ---- 안드로이드: 감지 상태·위젯·Live Update·떠다니는 고양이 ----

  static Future<CatStatus> status() async {
    final m = await _call<Map<Object?, Object?>>('status');
    return CatStatus.fromMap(m ?? const {});
  }

  /// 테스트 버튼: 가짜 감지 (안드로이드는 FakeSnapshot으로 스냅샷도 만든다).
  static Future<void> reportDetection(bool detected) => _call<void>('reportDetection', detected);

  static Future<void> setLiveUpdateEnabled(bool on) => _call<void>('setLiveUpdateEnabled', on);

  /// Android 16+ Live Update(상태 표시줄 칩)를 쓸 수 있는지. 아니면 설정으로 보낸다.
  static Future<bool> canPostPromoted() async => await _call<bool>('canPostPromoted') ?? true;

  static Future<void> openNotificationSettings() => _call<void>('openNotificationSettings');

  static Future<void> requestNotificationPermission() => _call<void>('requestNotificationPermission');

  static Future<void> pinWidget() => _call<void>('pinWidget');

  static Future<bool> floatingCatRunning() async => await _call<bool>('floatingCatRunning') ?? false;

  /// 다른 앱 위 표시 권한이 없으면 설정 화면을 연다 (돌아오면 다시 눌러야 한다).
  static Future<bool> startFloatingCat() async => await _call<bool>('startFloatingCat') ?? false;

  static Future<void> stopFloatingCat() => _call<void>('stopFloatingCat');

  // ---- 안드로이드: 온디바이스 MediaPipe 고양이·강아지 감지 ----

  static bool get supportsPetDetection => !kIsWeb && Platform.isAndroid;

  static Future<void> startPetDetection(
    String trackId, {
    String? cameraName,
    String? geminiApiKey,
    String? aiProxyUrl,
    String? gridPreset,
    bool enforceDailyQuota = false,
  }) {
    if (!supportsPetDetection) return Future.value();
    return _call<void>('startPetDetection', {
      'trackId': trackId,
      'cameraName': cameraName,
      'enforceDailyQuota': enforceDailyQuota,
      if (geminiApiKey != null && geminiApiKey.isNotEmpty) 'geminiApiKey': geminiApiKey,
      if (aiProxyUrl != null && aiProxyUrl.isNotEmpty) 'aiProxyUrl': aiProxyUrl,
      if (gridPreset != null && gridPreset.isNotEmpty) 'gridPreset': gridPreset,
    });
  }

  /// Gemini 2.5 Flash-Lite 스토리보드 그리드 프리셋 전환 ('3x2' | '2x3' | '3x3').
  static Future<void> setPetVlmGridPreset(String preset) {
    if (!supportsPetDetection) return Future.value();
    return _call<void>('setPetVlmGridPreset', preset);
  }

  /// 앱 내부 영구 저장 폴더 경로 (추억 영상 클립 보관용).
  static Future<String?> getAppFilesDir() => _call<String>('getAppFilesDir');

  /// 로컬 MP4 영상을 기기 갤러리(iOS 사진 앱 / 안드로이드 Movies/CatCam)에 바로 저장한다.
  /// 성공하면 null, 실패하면 사람이 읽을 안내 문구를 반환한다.
  static Future<String?> saveVideoToGallery(String filePath) =>
      _call<String>('saveVideoToGallery', filePath);

  /// 로컬 MP4 영상의 첫 대표 프레임을 작은 JPEG Base64 썸네일로 추출한다 (안드로이드 카메라 폰용).
  static Future<String?> extractVideoThumbnail(String filePath) {
    if (!Platform.isAndroid) return Future.value(null);
    return _call<String>('extractVideoThumbnail', filePath);
  }

  /// 안드로이드 12+에서 WebRTC 말하기 소리가 수화기(earpiece)로 빠지지 않도록 외부 스피커를 강제 지정한다.
  static Future<void> forceSpeakerphone(bool on) {
    if (!Platform.isAndroid) return Future.value();
    return _call<void>('forceSpeakerphone', on);
  }

  static Future<void> stopPetDetection() {
    if (!supportsPetDetection) return Future.value();
    return _call<void>('stopPetDetection');
  }

  static Future<bool> isPetModelCached() async {
    if (!supportsPetDetection) return false;
    return await _call<bool>('isPetModelCached') ?? false;
  }

  static Stream<PetDetectionEvent> petDetectionEvents() {
    if (!supportsPetDetection) return const Stream.empty();
    return _petStream ??= _petDetectionEvents
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) => PetDetectionEvent.fromMap(e as Map<Object?, Object?>));
  }

  // ---- iOS: Live Activity·PIP ----

  static Future<bool> supportsLiveActivity() async => await _call<bool>('supportsLiveActivity') ?? false;

  static Future<bool> liveActivityRunning() async => await _call<bool>('liveActivityRunning') ?? false;

  /// 성공하면 null, 아니면 사람이 읽을 안내 문구.
  static Future<String?> startLiveActivity() => _call<String>('startLiveActivity');

  static Future<void> toggleLiveActivityNap() => _call<void>('toggleLiveActivityNap');

  static Future<void> stopLiveActivity() => _call<void>('stopLiveActivity');

  /// PIP 창 켜기/끄기. 사람이 읽을 안내 문구(없으면 null).
  static Future<String?> togglePip() => _call<String>('togglePip');

  static Future<bool> pipActive() async => await _call<bool>('pipActive') ?? false;
}

/// 위젯·알림·앱 화면이 함께 보는 고양이 감지 상태 (안드로이드 CatStatusStore).
class CatStatus {
  const CatStatus({
    this.detected = false,
    this.lastSeenMillis = 0,
    this.cameraName = '거실',
    this.confidence = 0,
    this.liveUpdateEnabled = true,
    this.snapshotPath,
    this.snapshotVersion = 0,
    this.animMode = 'play',
    this.catSkin = 'nanobanana',
    this.catBreed = 'cheese_tabby',
    this.isViewerMode = true,
    this.aiDeveloperMode = false,
  });

  factory CatStatus.fromMap(Map<Object?, Object?> m) => CatStatus(
        detected: m['detected'] == true,
        lastSeenMillis: (m['lastSeenMillis'] as num?)?.toInt() ?? 0,
        cameraName: (m['cameraName'] as String?) ?? '거실',
        confidence: (m['confidence'] as num?)?.toInt() ?? 0,
        liveUpdateEnabled: m['liveUpdateEnabled'] != false,
        snapshotPath: m['snapshotPath'] as String?,
        snapshotVersion: (m['snapshotVersion'] as num?)?.toInt() ?? 0,
        animMode: (m['animMode'] as String?) ?? 'play',
        catSkin: (m['catSkin'] as String?) ?? 'nanobanana',
        catBreed: (m['catBreed'] as String?) ?? 'cheese_tabby',
        isViewerMode: m['isViewerMode'] != false,
        aiDeveloperMode: m['aiDeveloperMode'] == true,
      );

  final bool detected;
  final int lastSeenMillis;
  final String cameraName;
  final int confidence;
  final bool liveUpdateEnabled;
  final String? snapshotPath;
  final int snapshotVersion;
  final String animMode;
  final String catSkin;
  final String catBreed;
  final bool isViewerMode;
  final bool aiDeveloperMode;
}

/// "방금 전", "3분 전" 같은 상대 시간.
String relativeTimeText(int millis) {
  if (millis <= 0) return '기록 없음';
  final t = DateTime.fromMillisecondsSinceEpoch(millis);
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return '방금 전';
  if (d.inHours < 1) return '${d.inMinutes}분 전';
  if (d.inDays < 1) return '${d.inHours}시간 전';
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '${t.month}/${t.day} ${t.hour < 12 ? '오전' : '오후'} $h:${t.minute.toString().padLeft(2, '0')}';
}

/// MediaPipe 온디바이스 고양이·강아지 감지기 이벤트 (모델 다운로드 진행률 또는 실시간 박스 목록).
class PetDetectionEvent {
  const PetDetectionEvent({
    required this.type,
    this.state,
    this.progress = 0,
    this.cached = false,
    this.message,
    this.frameW = 0,
    this.frameH = 0,
    this.inferenceMs = 0,
    this.behavior = '',
    this.behaviorText = '',
    this.confidence = 0,
    this.gridPreset = '',
    this.boxes = const [],
  });

  factory PetDetectionEvent.fromMap(Map<Object?, Object?> m) {
    final rawBoxes = m['boxes'];
    final parsedBoxes = <PetBoundingBox>[
      if (rawBoxes is List)
        for (final item in rawBoxes)
          if (item is Map) PetBoundingBox.fromMap(item),
    ];
    return PetDetectionEvent(
      type: (m['type'] as String?) ?? '',
      state: m['state'] as String?,
      progress: (m['progress'] as num?)?.toInt() ?? 0,
      cached: m['cached'] == true,
      message: m['message'] as String?,
      frameW: (m['frameW'] as num?)?.toInt() ?? 0,
      frameH: (m['frameH'] as num?)?.toInt() ?? 0,
      inferenceMs: (m['inferenceMs'] as num?)?.toInt() ?? 0,
      behavior: (m['behavior'] as String?) ?? '',
      behaviorText: (m['behaviorText'] as String?) ?? '',
      confidence: (m['confidence'] as num?)?.toInt() ?? 0,
      gridPreset: (m['gridPreset'] as String?) ?? '',
      boxes: parsedBoxes,
    );
  }

  final String type; // 'state' | 'detections' | 'behavior'
  final String? state; // 'downloading' | 'ready' | 'error'
  final int progress;
  final bool cached;
  final String? message;
  final int frameW;
  final int frameH;
  final int inferenceMs;
  final String behavior;
  final String behaviorText;
  final int confidence;
  final String gridPreset;
  final List<PetBoundingBox> boxes;
}

class PetBoundingBox {
  const PetBoundingBox({
    required this.label,
    required this.score,
    required this.l,
    required this.t,
    required this.r,
    required this.b,
  });

  factory PetBoundingBox.fromMap(Map<Object?, Object?> m) => PetBoundingBox(
        label: (m['label'] as String?) ?? 'cat',
        score: (m['score'] as num?)?.toInt() ?? 0,
        l: (m['l'] as num?)?.toDouble() ?? 0,
        t: (m['t'] as num?)?.toDouble() ?? 0,
        r: (m['r'] as num?)?.toDouble() ?? 0,
        b: (m['b'] as num?)?.toDouble() ?? 0,
      );

  final String label; // 'cat' | 'dog'
  final int score; // 0..100
  final double l;
  final double t;
  final double r;
  final double b;

  bool get isDog => label == 'dog';
  String get koreanName => isDog ? '강아지' : '고양이';
}
