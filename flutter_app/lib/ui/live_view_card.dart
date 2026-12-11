import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../home/home_store.dart';
import '../pairing/pair_info.dart';
import '../pairing/pairing_store.dart';
import '../rtc/cloud_signaling.dart';
import '../rtc/signaling.dart';
import '../rtc/viewer_client.dart';
import '../usage/usage_log.dart';
import 'common.dart';
import 'toss_design.dart';

typedef _PcState = RTCPeerConnectionState;

/// 카메라 추가·해제를 할 수 있는지: 주인이거나, 집 기능이 꺼져 있을 때(같은 와이파이만 쓰는 경우).
bool get canManageCameras => !HomeStore.instance.ready || HomeStore.instance.isOwner;

/// 뷰어 폰의 실시간 보기 카드.
class LiveViewCard extends StatefulWidget {
  const LiveViewCard({super.key});

  @override
  State<LiveViewCard> createState() => _LiveViewCardState();
}

class _LiveViewCardState extends State<LiveViewCard> {
  final store = PairingStore.instance;
  String? _scanError;

  Future<void> _scan() async {
    setState(() => _scanError = null);
    final err = await scanAndAddCamera(context);
    if (mounted) setState(() => _scanError = err);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([store, HomeStore.instance]),
        builder: (context, _) {
          final canManage = canManageCameras;
          final cameras = store.cameras;
          final camera = cameras.where((c) => c.id == store.selectedId).firstOrNull ?? cameras.firstOrNull;
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      TossGraphic(TossGraphicKind.liveStream, size: 24),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '실시간 보기',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                            color: TossColors.ink900,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (camera == null && !canManage) ...[
                    const Text(
                      '주인이 카메라를 연동하면 여기에 자동으로 보여요.',
                      style: TextStyle(color: TossColors.ink500, fontSize: 14),
                    ),
                  ] else if (camera == null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
                      decoration: BoxDecoration(
                        color: TossColors.tileGray,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          const TossGraphic(TossGraphicKind.cameraDevice, size: 44),
                          const SizedBox(height: 10),
                          const Text(
                            '아직 연동된 카메라가 없어요',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: TossColors.ink900),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            '카메라로 쓸 공기계 화면의 QR을 찍어 연결해 보세요',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: TossColors.ink500, fontSize: 13),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(onPressed: _scan, child: const Text('카메라 연동하기')),
                        ],
                      ),
                    ),
                  ] else ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final c in cameras)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                selected: c.id == camera.id,
                                label: Text(c.displayName),
                                onSelected: (_) => store.select(c.id),
                              ),
                            ),
                          if (canManage && cameras.length < PairingStore.maxCameras)
                            ActionChip(label: const Text('+ 카메라 추가'), onPressed: _scan),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    PairedCameraView(key: ValueKey(camera.id), saved: camera),
                  ],
                  if (_scanError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        _scanError!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
}

class PairedCameraView extends StatefulWidget {
  const PairedCameraView({super.key, required this.saved});

  final SavedCamera saved;

  @override
  State<PairedCameraView> createState() => _PairedCameraViewState();
}

class _PairedCameraViewState extends State<PairedCameraView> with WidgetsBindingObserver {
  final store = PairingStore.instance;
  final _renderer = RTCVideoRenderer();
  late final ViewerClient _client = ViewerClient(_renderer);
  bool _ready = false;

  static const _bgGraceDuration = Duration(seconds: 30);
  static const _connectCooldown = Duration(seconds: 3);

  UsageSession? _usage;
  Timer? _bgGraceTimer;
  Timer? _cooldownTimer;
  DateTime? _lastConnectAt;
  int _attempt = 0;
  String _status = '연결 안 됨';
  bool _connected = false;
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _renderer.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _bgGraceTimer?.cancel();
    _cooldownTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _disconnect(updateUi: false);
    Future<void>.delayed(const Duration(milliseconds: 500), _renderer.dispose);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      // 잠깐 다른 앱에 갔다 돌아올 때 매번 재시그널링하지 않도록 30초간 연결을 유지한다.
      if (_connected || _connecting) {
        _usage?.pause();
        _bgGraceTimer?.cancel();
        _bgGraceTimer = Timer(_bgGraceDuration, () {
          if (mounted) _disconnect();
        });
      }
    } else if (state == AppLifecycleState.resumed) {
      _bgGraceTimer?.cancel();
      _bgGraceTimer = null;
      if (_connected) {
        _usage?.resume();
      }
    }
  }

  bool get _inCooldown =>
      _lastConnectAt != null && DateTime.now().difference(_lastConnectAt!) < _connectCooldown;

  void _endUsage() {
    _usage?.finish();
    _usage = null;
  }

  void _disconnect({bool updateUi = true}) {
    _bgGraceTimer?.cancel();
    _bgGraceTimer = null;
    _attempt++;
    _endUsage();
    _client.close();
    if (updateUi && mounted) {
      setState(() {
        _connected = false;
        _connecting = false;
        _status = '연결 안 됨';
      });
    } else {
      _connected = false;
      _connecting = false;
    }
  }

  Future<void> _connect({bool bypassCooldown = false}) async {
    if (_connecting) return;
    if (!bypassCooldown && _inCooldown) return;
    _bgGraceTimer?.cancel();
    _bgGraceTimer = null;
    _lastConnectAt = DateTime.now();
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer(_connectCooldown, () {
      if (mounted) setState(() {});
    });

    final attempt = ++_attempt;
    setState(() {
      _status = '연결 중…';
      _connected = false;
      _connecting = true;
    });
    _endUsage();
    final camera = widget.saved.info;
    final session = UsageSession(camera.id);
    _usage = session;
    final cloud = CloudSignaling.isAvailable;
    try {
      final name = await _client.connect(
        camera: camera,
        viewerId: store.viewerId(),
        viewerName: store.myName,
        onState: (state) {
          if (attempt != _attempt || !mounted) return;
          switch (state) {
            case _PcState.RTCPeerConnectionStateConnected:
              session.onConnected();
              () async {
                await Future<void>.delayed(const Duration(seconds: 2));
                while (session.isOpen) {
                  final stats = await _client.linkStats().catchError((Object _) => null);
                  if (stats != null) session.updateLink(stats);
                  await Future<void>.delayed(const Duration(seconds: 10));
                }
              }();
            case _PcState.RTCPeerConnectionStateFailed || _PcState.RTCPeerConnectionStateClosed:
              session.finish();
            default:
          }
          final connected = state == _PcState.RTCPeerConnectionStateConnected;
          final stillConnecting = !connected &&
              state != _PcState.RTCPeerConnectionStateFailed &&
              state != _PcState.RTCPeerConnectionStateDisconnected &&
              state != _PcState.RTCPeerConnectionStateClosed;
          setState(() {
            _connected = connected;
            _connecting = stillConnecting;
            _status = switch (state) {
              _PcState.RTCPeerConnectionStateConnected => '실시간 연결됨',
              _PcState.RTCPeerConnectionStateFailed =>
                cloud ? '연결 실패 (이 망에선 직접 연결이 막혀 있을 수 있어요)' : '연결 실패 (같은 와이파이인지 확인)',
              _PcState.RTCPeerConnectionStateDisconnected || _PcState.RTCPeerConnectionStateClosed => '연결 끊김',
              _ => '연결 중…',
            };
          });
        },
      );
      if (name != null) store.updateCameraName(camera.id, name);
    } catch (e) {
      session.finish();
      if (attempt != _attempt || !mounted) return;
      setState(() {
        _connecting = false;
        _status = switch (e) {
          UnauthorizedException() => '인증 오류: $e',
          ViewerRejectedException() => '접속 제한: $e',
          CameraOfflineException() => "$e (카메라에서 '새 코드'를 눌렀다면 다시 찍어주세요)",
          _ when cloud => '인터넷 연결을 확인해 주세요. ($e)',
          _ => '카메라를 못 찾았어요. 같은 와이파이인지, 카메라 앱이 켜져 있는지 확인해 주세요.',
        };
      });
    }
  }

  Future<void> _openFullscreen() async {
    if (!_ready) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullscreenCameraPage(
          renderer: _renderer,
          cameraName: widget.saved.displayName,
          connected: _connected,
          onTalking: _client.setTalking,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.saved;
    final statusDot = _connected
        ? TossColors.green
        : _status == '연결 중…'
            ? TossColors.blue
            : TossColors.ink300;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: const Color(0xFF151922),
                  child: _ready
                      ? GestureDetector(
                          onDoubleTap: _openFullscreen,
                          child: RTCVideoView(_renderer),
                        )
                      : null,
                ),
                if (_ready)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Material(
                      color: const Color(0xA6191F28),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        onTap: _openFullscreen,
                        borderRadius: BorderRadius.circular(10),
                        child: const Padding(
                          padding: EdgeInsets.all(7),
                          child: Icon(Icons.fullscreen_rounded, color: Colors.white, size: 22),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: statusDot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${saved.displayName} · $_status',
                style: TextStyle(
                  fontSize: 13,
                  color: _connected ? TossColors.ink700 : TossColors.ink500,
                  fontWeight: _connected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TalkButton(enabled: _connected, onTalking: _client.setTalking),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: (_connected || _connecting) ? _disconnect : null,
                child: const Text('끊기'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: (_connected || _connecting || _inCooldown) ? null : _connect,
                child: Text(_connected ? '연결됨' : (_connecting ? '연결 중…' : '연결')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// "누르고 말하기": 누르는 동안만 내 목소리가 카메라 폰 스피커로 나간다.
class TalkButton extends StatefulWidget {
  const TalkButton({super.key, required this.enabled, required this.onTalking});

  final bool enabled;
  final Future<void> Function(bool on) onTalking;

  @override
  State<TalkButton> createState() => _TalkButtonState();
}

class _TalkButtonState extends State<TalkButton> {
  bool _talking = false;

  @override
  void didUpdateWidget(TalkButton old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && _talking) _stop();
  }

  Future<void> _start() async {
    if (!widget.enabled || _talking) return;
    if (!await Permission.microphone.isGranted) {
      final status = await Permission.microphone.request();
      if (!mounted) return;
      if (status.isGranted) {
        showToast(context, '이제 버튼을 누르고 있는 동안 말하면 돼요');
      } else if (status.isPermanentlyDenied || status.isRestricted) {
        showToast(context, '마이크 권한이 꺼져 있어요. 설정에서 허용해 주세요');
        unawaited(openAppSettings());
      } else {
        showToast(context, '말하기를 쓰려면 마이크 권한이 필요해요');
      }
      return;
    }
    setState(() => _talking = true);
    try {
      await widget.onTalking(true);
    } catch (e) {
      if (mounted) {
        setState(() => _talking = false);
        showToast(context, '마이크를 못 켰어요: $e');
      }
    }
  }

  void _stop() {
    if (!_talking) return;
    setState(() => _talking = false);
    widget.onTalking(false);
  }

  @override
  Widget build(BuildContext context) {
    final bg = !widget.enabled
        ? TossColors.tileGray
        : _talking
            ? TossColors.red
            : TossColors.blueSoft;
    final fg = !widget.enabled
        ? TossColors.ink500
        : _talking
            ? TossColors.white
            : TossColors.blueText;
    return Listener(
      onPointerDown: (_) => _start(),
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.enabled)
              const Icon(Icons.mic_off_rounded, size: 19, color: TossColors.ink500)
            else
              TossGraphic(_talking ? TossGraphicKind.micActive : TossGraphicKind.micTalk, size: 20),
            const SizedBox(width: 8),
            Text(
              !widget.enabled
                  ? '연결되면 말할 수 있어요'
                  : _talking
                      ? '말하는 중… (떼면 꺼져요)'
                      : '누르고 있는 동안 말하기',
              style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: -0.2),
            ),
          ],
        ),
      ),
    );
  }
}

/// 모바일 CCTV 전체 화면 보기 (기존 WebRTC 렌더러를 그대로 사용해 재연결/Firebase 호출 없음).
class _FullscreenCameraPage extends StatefulWidget {
  const _FullscreenCameraPage({
    required this.renderer,
    required this.cameraName,
    required this.connected,
    required this.onTalking,
  });

  final RTCVideoRenderer renderer;
  final String cameraName;
  final bool connected;
  final Future<void> Function(bool on) onTalking;

  @override
  State<_FullscreenCameraPage> createState() => _FullscreenCameraPageState();
}

class _FullscreenCameraPageState extends State<_FullscreenCameraPage> {
  bool _showOverlay = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onTap: () => setState(() => _showOverlay = !_showOverlay),
            child: RTCVideoView(widget.renderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain),
          ),
          if (_showOverlay) ...[
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xB3191F28),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: widget.connected ? TossColors.green : TossColors.ink300,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.cameraName,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Material(
                        color: const Color(0xB3191F28),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: () => Navigator.of(context).pop(),
                          borderRadius: BorderRadius.circular(12),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.fullscreen_exit_rounded, color: Colors.white, size: 24),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: 14,
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: TalkButton(enabled: widget.connected, onTalking: widget.onTalking),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
