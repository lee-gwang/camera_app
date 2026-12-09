import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../home/home_store.dart';
import '../pairing/pair_info.dart';
import '../pairing/pairing_store.dart';
import '../rtc/cloud_signaling.dart';
import '../rtc/signaling.dart';
import '../rtc/viewer_client.dart';
import '../usage/usage_log.dart';
import 'common.dart';

typedef _PcState = RTCPeerConnectionState;

/// 카메라 추가·해제를 할 수 있는지: 주인이거나, 집 기능이 꺼져 있을 때(같은 와이파이만 쓰는 경우).
bool get canManageCameras => !HomeStore.instance.ready || HomeStore.instance.isOwner;

/// 뷰어 폰의 실시간 보기 카드.
/// 카메라를 최대 3대까지 연동해 두고 골라서 본다. 고른 카메라는 들어오자마자 자동으로 연결된다.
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

  Future<void> _editMyName() async {
    final v = await showNameDialog(context, title: '내 별명 (카메라 폰에 보여요)', initial: store.myName, hint: '예: 엄마, 아빠');
    if (v != null) store.setMyName(v);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([store, HomeStore.instance]),
        builder: (context, _) {
          // 가족(주인 아님)은 주인 카메라를 자동으로 받는다 → 추가·해제 버튼 없음.
          final canManage = canManageCameras;
          final cameras = store.cameras;
          final camera = cameras.where((c) => c.id == store.selectedId).firstOrNull ?? cameras.firstOrNull;
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('📡 실시간 보기', style: TextStyle(fontWeight: FontWeight.bold))),
                      TextButton(onPressed: _editMyName, child: Text('👤 ${store.myName}')),
                    ],
                  ),
                  if (camera == null && !canManage) ...[
                    const Text('주인이 카메라를 연동하면 여기에 자동으로 보여요.'),
                  ] else if (camera == null) ...[
                    const Text('아직 연동된 카메라가 없어요. 카메라 폰 화면의 QR을 찍어주세요.'),
                    const SizedBox(height: 10),
                    FilledButton(onPressed: _scan, child: const Text('카메라 연동하기 (QR 스캔)')),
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
                    const SizedBox(height: 10),
                    PairedCameraView(key: ValueKey(camera.id), saved: camera),
                  ],
                  if (_scanError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_scanError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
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

  /// 지금 연결 시도의 사용량 기록 (끝날 때 Firestore에 1번 쓴다).
  UsageSession? _usage;

  /// 연결 시도마다 올라간다 → 끊은 뒤 늦게 끝난 예전 시도의 결과는 버린다.
  int _attempt = 0;
  String _status = '연결 안 됨';
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _renderer.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _connect();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disconnect(updateUi: false);
    // close가 끝난 뒤 렌더러를 버린다.
    Future<void>.delayed(const Duration(milliseconds: 500), _renderer.dispose);
    super.dispose();
  }

  /// 화면이 안 보이면 (홈으로 나감·화면 꺼짐) 바로 끊고, 다시 보이면 자동 재연결.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _disconnect();
    } else if (state == AppLifecycleState.resumed && !_connected && _status != '연결 중…') {
      _connect();
    }
  }

  void _endUsage() {
    _usage?.finish();
    _usage = null;
  }

  void _disconnect({bool updateUi = true}) {
    _attempt++;
    _endUsage();
    _client.close();
    if (updateUi && mounted) {
      setState(() {
        _connected = false;
        _status = '연결 안 됨';
      });
    }
  }

  Future<void> _connect() async {
    final attempt = ++_attempt;
    setState(() {
      _status = '연결 중…';
      _connected = false;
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
              // 연결 경로·수신량을 10초마다 갱신 (끝날 때 마지막 값이 기록된다).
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
          setState(() {
            _connected = state == _PcState.RTCPeerConnectionStateConnected;
            _status = switch (state) {
              _PcState.RTCPeerConnectionStateConnected => '연결됨',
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
      if (attempt != _attempt || !mounted) return; // 직접 끊음 (홈으로 나감 등)
      setState(() {
        _status = switch (e) {
          UnauthorizedException() => '🔒 $e',
          ViewerRejectedException() => '🚫 $e',
          CameraOfflineException() => "$e (카메라에서 '새 QR'을 눌렀다면 QR을 다시 찍어주세요)",
          _ when cloud => '인터넷 연결을 확인해 주세요. ($e)',
          _ => '카메라를 못 찾았어요. 같은 와이파이인지, 카메라 앱이 켜져 있는지 확인해 주세요. '
              '(IP가 바뀌었으면 연동 해제 후 QR을 다시 찍어주세요)',
        };
      });
    }
  }

  Future<void> _rename() async {
    final v = await showNameDialog(
      context,
      title: '카메라 별명 (나만 보여요)',
      initial: widget.saved.displayName,
      hint: widget.saved.info.name,
    );
    if (v != null) store.renameCamera(widget.saved.id, v);
  }

  void _share() {
    final info = widget.saved.info;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('카메라 QR 공유'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "가족 폰의 냥캠 앱(또는 기본 카메라)으로 찍으면 '${info.name}'을 같이 볼 수 있어요. "
              '한 카메라는 ${PairingStore.maxViewers}명까지 볼 수 있어요.',
            ),
            const SizedBox(height: 8),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: info.toUri(), size: 220),
            ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기'))],
      ),
    );
  }

  Future<void> _confirmUnpair() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("'${widget.saved.displayName}' 연동을 해제할까요?"),
        content: const Text('다시 보려면 QR을 다시 찍어야 해요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('해제')),
        ],
      ),
    );
    if (ok != true) return;
    _disconnect();
    store.removeCamera(widget.saved.id);
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.saved;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('📷 ${saved.displayName}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (saved.alias != null && saved.alias != saved.info.name)
                    Text('카메라 이름: ${saved.info.name}', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            TextButton(onPressed: _rename, child: const Text('별명')),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(color: Colors.black, child: _ready ? RTCVideoView(_renderer) : null),
          ),
        ),
        const SizedBox(height: 6),
        Text(_status, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        TalkButton(enabled: _connected, onTalking: _client.setTalking),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(onPressed: _connect, child: const Text('다시 연결')),
            OutlinedButton(onPressed: _disconnect, child: const Text('끊기')),
          ],
        ),
        if (canManageCameras)
          Wrap(
            spacing: 8,
            children: [
              // 집(가족) 기능이 없을 때(인터넷 없음)만 예전처럼 카메라 QR을 직접 나눠 준다.
              if (!HomeStore.instance.ready) TextButton(onPressed: _share, child: const Text('카메라 QR 공유')),
              TextButton(onPressed: _confirmUnpair, child: const Text('연동 해제')),
            ],
          ),
      ],
    );
  }
}

/// "누르고 말하기": 누르는 동안만 내 목소리가 카메라 폰 스피커로 나간다 (떼면 바로 꺼짐).
/// 처음 누를 때 마이크 권한을 묻는다. 잡음·에코 제거는 WebRTC가 해 준다.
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
    // 연결이 끊기면 말하기도 끈다.
    if (!widget.enabled && _talking) _stop();
  }

  Future<void> _start() async {
    if (!widget.enabled || _talking) return;
    if (!await Permission.microphone.isGranted) {
      final ok = (await Permission.microphone.request()).isGranted;
      if (mounted) showToast(context, ok ? '이제 버튼을 누르고 있는 동안 말하면 돼요' : '말하기를 쓰려면 마이크 권한이 필요해요');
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
        ? const Color(0xFFBDBDBD)
        : _talking
            ? const Color(0xFFD32F2F)
            : Theme.of(context).colorScheme.primary;
    return Listener(
      onPointerDown: (_) => _start(),
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
        alignment: Alignment.center,
        child: Text(
          !widget.enabled
              ? '🎤 연결되면 말할 수 있어요'
              : _talking
                  ? '🔴 말하는 중… (떼면 꺼져요)'
                  : '🎤 누르고 있는 동안 말하기',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
