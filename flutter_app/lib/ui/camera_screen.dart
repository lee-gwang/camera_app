import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../native/native_bridge.dart';
import '../pairing/pair_info.dart';
import '../pairing/pairing_store.dart';
import '../rtc/camera_streamer.dart';
import '../rtc/cloud_signaling.dart';
import '../rtc/lan_signaling_server.dart';
import '../rtc/rtc.dart';
import '../rtc/signaling.dart';
import 'common.dart';
import 'toss_design.dart';

typedef _PcState = RTCPeerConnectionState;

/// 공기계(카메라 역할) 화면: 후면 카메라를 WebRTC로 내보내고, 뷰어가 붙으면 영상을 보낸다.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, required this.onChangeRole});

  final VoidCallback onChangeRole;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  final store = PairingStore.instance;
  final _renderer = RTCVideoRenderer();
  late final CameraStreamer _streamer = CameraStreamer(_renderer);
  LanSignalingServer? _server;
  VoidCallback? _stopCloud;

  bool? _granted;
  String? _ip;
  bool get _cloud => CloudSignaling.isAvailable;

  /// 뷰어ID → 연결 상태 (보는 사람 목록에 "보는 중" 표시).
  final _states = <String, _PcState>{};
  List<String> _talkers = const [];
  Timer? _talkTimer;
  final _lastHeard = <String, int>{};

  bool _showQr = true;
  bool _showViewers = false;
  bool _rendererReady = false;

  // 온디바이스 AI 고양이·강아지 감지 상태 (안드로이드 YOLOv10s ONNX)
  StreamSubscription<PetDetectionEvent>? _petSub;
  String _aiState = 'idle'; // 'idle' | 'downloading' | 'ready' | 'error'
  int _aiProgress = 0;
  String? _aiError;
  int _frameW = 0;
  int _frameH = 0;
  int _inferenceMs = 0;
  String _behaviorText = '';
  List<PetBoundingBox> _boxes = const [];
  bool? _lastAiDetected;
  String _lastAiMode = '';
  int _lastAiPubMs = 0;
  int _lastBoxSeenMs = 0;

  bool get _aiEnabled => store.aiEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // CCTV는 계속 켜져 있어야 하니까 이 화면에 있는 동안 화면 꺼짐 방지.
    WakelockPlus.enable();
    store.addListener(_onStore);
    if (NativeBridge.supportsPetDetection) {
      _petSub = NativeBridge.petDetectionEvents().listen(_onPetDetectionEvent);
    }
    _start();
  }

  void _onPetDetectionEvent(PetDetectionEvent e) {
    if (!mounted) return;
    if (e.type == 'state') {
      setState(() {
        _aiState = e.state ?? 'idle';
        if (e.state == 'downloading') _aiProgress = e.progress;
        if (e.state == 'error') _aiError = e.message;
      });
    } else if (e.type == 'detections') {
      final detected = e.boxes.isNotEmpty;
      final mode = detected ? (e.behavior.isEmpty ? 'play' : e.behavior) : 'none';
      _publishAiStateIfNeeded(detected, mode);
      setState(() {
        _aiState = 'ready';
        _frameW = e.frameW;
        _frameH = e.frameH;
        _inferenceMs = e.inferenceMs;
        _behaviorText = e.behaviorText;
        _boxes = e.boxes;
      });
    }
  }

  void _publishAiStateIfNeeded(bool detected, String mode, {bool force = false}) {
    if (!_cloud) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (detected) {
      _lastBoxSeenMs = now;
      if (force || _lastAiDetected != true || _lastAiMode != mode || now - _lastAiPubMs >= 4000) {
        _lastAiDetected = true;
        _lastAiMode = mode;
        _lastAiPubMs = now;
        unawaited(CloudSignaling.publishAiState(
          store.cameraInfo(),
          detected: true,
          mode: mode,
          cameraName: store.cameraName,
        ));
      }
      return;
    }
    if (force || (_lastAiDetected == true && now - _lastBoxSeenMs >= 4500)) {
      _lastAiDetected = false;
      _lastAiMode = 'none';
      _lastAiPubMs = now;
      unawaited(CloudSignaling.publishAiState(
        store.cameraInfo(),
        detected: false,
        mode: 'none',
        cameraName: store.cameraName,
      ));
    }
  }

  void _syncPetDetector(String? trackId) {
    if (!NativeBridge.supportsPetDetection) return;
    if (_aiEnabled && trackId != null) {
      NativeBridge.startPetDetection(trackId, cameraName: store.cameraName);
    } else {
      NativeBridge.stopPetDetection();
      _publishAiStateIfNeeded(false, 'none', force: true);
      if (mounted && _boxes.isNotEmpty) {
        setState(() => _boxes = const []);
      }
    }
  }

  void _toggleAiDetection() {
    if (_aiEnabled && _aiState == 'error') {
      setState(() => _aiState = 'idle');
      _syncPetDetector(_streamer.videoTrackId);
      return;
    }
    final next = !_aiEnabled;
    store.setAiEnabled(next);
    if (!next && mounted) {
      setState(() => _boxes = const []);
    }
    _syncPetDetector(_streamer.videoTrackId);
  }

  void _onStore() {
    _syncPetDetector(_streamer.videoTrackId);
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    await _renderer.initialize();
    _rendererReady = true;
    final status = await Permission.camera.request();
    if (!mounted) return;
    setState(() => _granted = status.isGranted);
    if (!status.isGranted) return;

    _ip = await Rtc.localIpv4();
    _streamer.onPeerState = (id, state) {
      if (!mounted) return;
      setState(() {
        _states[id] = state;
        // 처음 누가 붙으면 QR을 자동으로 숨긴다 (가족 초대는 "연동 QR"로 다시 띄운다).
        if (state == _PcState.RTCPeerConnectionStateConnected) _showQr = false;
      });
      _updateTalkTimer();
    };
    _streamer.onVideoTrackChanged = _syncPetDetector;
    try {
      await _streamer.startCapture();
    } catch (e) {
      if (mounted) showToast(context, '카메라를 못 켰어요: $e');
    }
    if (_cloud) {
      _listenCloud();
    } else {
      _server = LanSignalingServer(authorize: store.isValidKey, onOffer: _handleOffer)..start();
    }
    if (mounted) setState(() {});
  }

  void _listenCloud() {
    _stopCloud?.call();
    _stopCloud = CloudSignaling.listenAsCamera(store.cameraInfo(), _handleOffer);
  }

  /// 뷰어 연결 요청 처리: 보는 사람 3명 제한·내보낸 사람 확인 후 answer.
  Future<CameraReply> _handleOffer(ViewerOffer offer) async {
    switch (store.admit(offer.viewerId, offer.viewerName, offer.device)) {
      case Admission.full:
        return const RejectedReply(RejectCode.full);
      case Admission.removed:
        return const RejectedReply(RejectCode.removed);
      case Admission.ok:
        if (!_streamer.capturing) await _streamer.startCapture();
        return AnswerReply(await _streamer.answer(offer.viewerId, offer.sdp), store.cameraName);
    }
  }

  int get _watching => _states.values.where((s) => s == _PcState.RTCPeerConnectionStateConnected).length;

  /// "○○님이 말하는 중": 받는 소리 크기를 0.4초마다 보고, 말이 끊겨도 1.2초는 표시를 유지 (깜빡임 방지).
  void _updateTalkTimer() {
    if (_watching == 0) {
      _talkTimer?.cancel();
      _talkTimer = null;
      _lastHeard.clear();
      if (_talkers.isNotEmpty) setState(() => _talkers = const []);
      return;
    }
    _talkTimer ??= Timer.periodic(const Duration(milliseconds: 400), (_) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final id in await _streamer.talkingViewers()) {
        _lastHeard[id] = now;
      }
      _lastHeard.removeWhere((_, t) => now - t > 1200);
      final next = _lastHeard.keys.toList()..sort();
      if (mounted && next.join() != _talkers.join()) setState(() => _talkers = next);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_granted != true) return;
    // 화면이 보일 때만 카메라 켜기 (잠금/백그라운드에선 OS가 카메라를 막는다).
    if (state == AppLifecycleState.resumed) {
      _streamer.startCapture().catchError((Object _) {});
    } else if (state == AppLifecycleState.paused) {
      _streamer.pauseCapture();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.removeListener(_onStore);
    WakelockPlus.disable();
    _talkTimer?.cancel();
    _petSub?.cancel();
    NativeBridge.stopPetDetection();
    _publishAiStateIfNeeded(false, 'none', force: true);
    _stopCloud?.call();
    _server?.stop();
    _streamer.stop().whenComplete(_renderer.dispose);
    super.dispose();
  }

  String _nameOf(String id) =>
      store.members.where((m) => m.id == id).firstOrNull?.name ?? PairingStore.defaultViewerName;

  Future<void> _resetKey() async {
    await _streamer.disconnectAll();
    store.resetCameraKey();
    setState(_states.clear);
    _updateTalkTimer();
    if (_cloud) _listenCloud();
  }

  Future<void> _rename() async {
    final v = await showNameDialog(context, title: '카메라 이름', initial: store.cameraName);
    if (v != null) store.setCameraName(v);
  }

  @override
  Widget build(BuildContext context) {
    final watchingNames = [
      for (final e in _states.entries)
        if (e.value == _PcState.RTCPeerConnectionStateConnected) _nameOf(e.key),
    ]..sort();
    final connecting = _states.values.any(
      (s) => s == _PcState.RTCPeerConnectionStateConnecting || s == _PcState.RTCPeerConnectionStateNew,
    );
    // 외부망 모드면 QR에 IP를 안 넣는다 (카메라 ID·비밀키로 Firestore 방을 찾는다).
    final qrHost = _cloud ? '' : _ip;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (_granted == true && _rendererReady) ...[
            Positioned.fill(child: RTCVideoView(_renderer)),
            if (_aiEnabled && _boxes.isNotEmpty && _frameW > 0 && _frameH > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: _PetBoxesOverlay(
                    frameW: _frameW,
                    frameH: _frameH,
                    behaviorText: _behaviorText,
                    boxes: _boxes,
                  ),
                ),
              ),
          ] else if (_granted == false)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('카메라 권한이 필요해요', style: TextStyle(color: Colors.white)),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: openAppSettings, child: const Text('설정에서 권한 허용')),
                ],
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      direction: Axis.vertical,
                      spacing: 8,
                      children: [
                        Pill(
                          store.cameraName,
                          const Color(0xD9191F28),
                          leading: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: TossColors.red, shape: BoxShape.circle),
                          ),
                        ),
                        if (!_cloud && _ip == null && _granted == true)
                          const Pill('와이파이에 연결해 주세요', Color(0x99000000)),
                        Pill(
                          watchingNames.isNotEmpty
                              ? '보는 중: ${watchingNames.join(', ')}'
                              : connecting
                                  ? '연결 중…'
                                  : '지금 보는 사람 없음',
                          const Color(0x99000000),
                          leading: watchingNames.isNotEmpty
                              ? const TossGraphic(TossGraphicKind.watchingEye, size: 16)
                              : null,
                        ),
                        if (_talkers.isNotEmpty)
                          Pill(
                            '${_talkers.map(_nameOf).join('님, ')}님이 말하는 중',
                            const Color(0xD92EB875),
                            leading: const TossGraphic(TossGraphicKind.speakerWave, size: 16),
                          ),
                        if (NativeBridge.supportsPetDetection && _granted == true) _buildAiPill(),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (!_showQr)
                        FilledButton(
                          onPressed: () => setState(() {
                            _showQr = true;
                            _showViewers = false;
                          }),
                          child: const Text('연동 QR'),
                        ),
                      const SizedBox(height: 8),
                      // 지금 실제로 보고 있는 사람 수 (등록된 사람 수는 눌러서 들어간 목록에서).
                      FilledButton(
                        onPressed: () => setState(() {
                          _showViewers = !_showViewers;
                          _showQr = false;
                        }),
                        child: Text('보는 사람 $_watching/${PairingStore.maxViewers}'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_showQr && qrHost != null && _granted == true)
            Center(child: _qrCard(qrHost))
          else if (_showViewers)
            Center(child: _viewersCard()),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: OutlinedButton(
                  onPressed: widget.onChangeRole,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0x99191F28),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('역할 바꾸기'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(List<Widget> children, {CrossAxisAlignment align = CrossAxisAlignment.center}) => Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: align, children: children),
      );

  static const _link = TossColors.blueText;

  /// 뷰어 폰으로 찍을 연동 QR. 안에 카메라 ID·비밀키(·같은 와이파이 모드면 IP)·카메라 이름이 들어 있다.
  Widget _qrCard(String host) => _card([
        const Text('보는 폰으로 QR을 찍어주세요', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: TossColors.ink900)),
        const SizedBox(height: 6),
        Text(
          '가족 ${PairingStore.maxViewers}명까지 같은 QR을 찍으면 돼요 (지금 ${store.members.length}명)',
          style: const TextStyle(fontSize: 12.5, color: TossColors.ink500),
        ),
        const SizedBox(height: 10),
        QrImageView(data: store.cameraInfo(host: host).toUri(), size: 240, backgroundColor: Colors.white),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TossGraphic(TossGraphicKind.cameraDevice, size: 20),
            const SizedBox(width: 6),
            Text(store.cameraName, style: const TextStyle(color: TossColors.ink900, fontWeight: FontWeight.w700)),
            TextButton(onPressed: _rename, child: const Text('이름 바꾸기', style: TextStyle(color: _link))),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(onPressed: _resetKey, child: const Text('새 QR (모두 연동 해제)', style: TextStyle(color: _link))),
            TextButton(
              onPressed: () => setState(() => _showQr = false),
              child: const Text('닫기', style: TextStyle(color: _link)),
            ),
          ],
        ),
      ]);

  /// 이 카메라에 등록된 보는 사람 목록 (최대 3명): 별명, 기기, 지금 보는 중인지.
  /// 등록 해제하면 바로 끊기고, "새 QR"을 만들기 전까지 그 기기는 다시 못 들어온다.
  Widget _viewersCard() {
    final members = store.members;
    bool watching(ViewerMember m) => _states[m.id] == _PcState.RTCPeerConnectionStateConnected;
    return _card(align: CrossAxisAlignment.start, [
      Text(
        '등록된 사람 ${members.length}/${PairingStore.maxViewers}',
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: TossColors.ink900),
      ),
      Text('지금 보는 중 ${members.where(watching).length}명', style: const TextStyle(fontSize: 12.5, color: TossColors.ink500)),
      const SizedBox(height: 12),
      if (members.isEmpty) const Text("아직 아무도 등록하지 않았어요. '연동 QR'을 보여주세요.", style: TextStyle(color: TossColors.ink500)),
      for (final m in members)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              const TossGraphic(TossGraphicKind.personAvatar, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.name, style: const TextStyle(color: TossColors.ink900, fontWeight: FontWeight.w700)),
                    Text(
                      m.device.isEmpty ? '기기 정보 없음 (앱 업데이트 전 등록)' : m.device,
                      style: const TextStyle(fontSize: 12, color: TossColors.ink500),
                    ),
                    Text(
                      watching(m) ? '● 지금 보는 중' : '○ 대기 중',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: watching(m) ? FontWeight.w600 : FontWeight.w400,
                        color: watching(m) ? TossColors.green : TossColors.ink500,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _confirmRemove(m),
                child: const Text('등록 해제', style: TextStyle(color: TossColors.red)),
              ),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: () => setState(() => _showViewers = false),
          child: const Text('닫기', style: TextStyle(color: _link)),
        ),
      ),
    ]);
  }

  Future<void> _confirmRemove(ViewerMember m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("'${m.name}' 등록을 해제할까요?"),
        content: Text(
          "${m.device.isNotEmpty ? '기기: ${m.device}\n' : ''}지금 보고 있으면 바로 끊겨요. 이 기기가 다시 보려면 '새 QR'을 만들어 다시 찍어야 해요.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('해제', style: TextStyle(color: Color(0xFFD32F2F))),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _streamer.disconnect(m.id);
    store.removeMember(m.id);
  }

  Widget _buildAiPill() {
    final String text;
    final Color bg;
    final Color dotColor;

    if (!_aiEnabled) {
      text = 'AI 자동 인식 꺼짐 (탭해서 켜기)';
      bg = const Color(0x99000000);
      dotColor = const Color(0xFF8B95A1);
    } else if (_aiState == 'downloading') {
      text = 'YOLO 모델 받는 중… $_aiProgress% (28MB)';
      bg = const Color(0xD91B64DA);
      dotColor = Colors.white;
    } else if (_aiState == 'error') {
      text = _aiError ?? 'YOLO 모델 오류 (탭해서 재시도)';
      bg = const Color(0xD9D32F2F);
      dotColor = Colors.white;
    } else if (_boxes.isNotEmpty) {
      final best = _boxes.reduce((a, b) => a.score >= b.score ? a : b);
      final extra = _boxes.length > 1 ? ' 외 ${_boxes.length - 1}' : '';
      final act = _behaviorText.isNotEmpty ? ' · $_behaviorText' : '';
      text = '${best.koreanName} ${best.score}%$extra$act · ${_inferenceMs}ms';
      bg = const Color(0xE61F9D55);
      dotColor = const Color(0xFFFFD54F);
    } else if (_aiState == 'ready') {
      final latency = _inferenceMs > 0 ? ' · ${_inferenceMs}ms' : '';
      text = 'YOLO 고양이·강아지 찾는 중$latency';
      bg = const Color(0xB3191F28);
      dotColor = TossColors.green;
    } else {
      text = 'YOLO 감지기 준비 중…';
      bg = const Color(0x99000000);
      dotColor = const Color(0xFFFFB300);
    }

    return GestureDetector(
      onTap: _toggleAiDetection,
      child: Pill(
        text,
        bg,
        leading: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

/// RTCVideoView(BoxFit.contain 기본값)와 정확히 같은 비율·여백으로 고양이·강아지 바운딩 박스를 그린다.
class _PetBoxesOverlay extends StatelessWidget {
  const _PetBoxesOverlay({
    required this.frameW,
    required this.frameH,
    required this.behaviorText,
    required this.boxes,
  });

  final int frameW;
  final int frameH;
  final String behaviorText;
  final List<PetBoundingBox> boxes;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        if (maxW <= 0 || maxH <= 0 || frameW <= 0 || frameH <= 0) {
          return const SizedBox.shrink();
        }
        final scale = math.min(maxW / frameW, maxH / frameH);
        final drawW = frameW * scale;
        final drawH = frameH * scale;
        final offsetX = (maxW - drawW) / 2;
        final offsetY = (maxH - drawH) / 2;

        return Stack(
          children: [
            for (final box in boxes) _buildBox(box, offsetX, offsetY, drawW, drawH),
          ],
        );
      },
    );
  }

  Widget _buildBox(PetBoundingBox box, double ox, double oy, double dw, double dh) {
    final left = ox + box.l * dw;
    final top = oy + box.t * dh;
    final width = math.max(12.0, (box.r - box.l) * dw);
    final height = math.max(12.0, (box.b - box.t) * dh);
    final accent = box.isDog ? const Color(0xFF29B6F6) : const Color(0xFFFFB300);

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: accent, width: 3),
              borderRadius: BorderRadius.circular(12),
              color: accent.withValues(alpha: 0.10),
            ),
          ),
          Positioned(
            left: 0,
            top: top > 32 ? -28 : 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${box.koreanName} ${box.score}%${behaviorText.isNotEmpty ? ' · $behaviorText' : ''}',
                style: const TextStyle(
                  color: Color(0xFF191F28),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
