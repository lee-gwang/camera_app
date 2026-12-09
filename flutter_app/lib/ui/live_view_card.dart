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

  Future<void> _editMyName() async {
    final v = await showNameDialog(context, title: '내 별명 (카메라 폰에 보여요)', initial: store.myName, hint: '예: 엄마, 아빠');
    if (v != null) store.setMyName(v);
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
                  Row(
                    children: [
                      const TossGraphic(TossGraphicKind.liveStream, size: 24),
                      const SizedBox(width: 8),
                      const Expanded(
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
                      InkWell(
                        borderRadius: BorderRadius.circular(99),
                        onTap: _editMyName,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: TossColors.tileGray,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const TossGraphic(TossGraphicKind.personAvatar, size: 18),
                              const SizedBox(width: 6),
                              Text(
                                store.myName,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: TossColors.ink700,
                                ),
                              ),
                            ],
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
                          FilledButton(onPressed: _scan, child: const Text('카메라 연동하기 (QR 스캔)')),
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

  UsageSession? _usage;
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
    Future<void>.delayed(const Duration(milliseconds: 500), _renderer.dispose);
    super.dispose();
  }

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
        _status = switch (e) {
          UnauthorizedException() => '인증 오류: $e',
          ViewerRejectedException() => '접속 제한: $e',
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
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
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
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('해제', style: TextStyle(color: TossColors.red)),
          ),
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
    final statusDot = _connected
        ? TossColors.green
        : _status == '연결 중…'
            ? TossColors.blue
            : TossColors.ink300;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const TossGraphic(TossGraphicKind.cameraDevice, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    saved.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: TossColors.ink900),
                  ),
                  if (saved.alias != null && saved.alias != saved.info.name)
                    Text('원래 이름: ${saved.info.name}', style: const TextStyle(fontSize: 12, color: TossColors.ink500)),
                ],
              ),
            ),
            TextButton(onPressed: _rename, child: const Text('별명 수정')),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(
              color: const Color(0xFF151922),
              child: _ready ? RTCVideoView(_renderer) : null,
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
                _status,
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
        // 참고 PNG 하단의 '퇴근' + '일 시작하기' 버튼 쌍 배치
        Row(
          children: [
            Expanded(child: OutlinedButton(onPressed: _disconnect, child: const Text('끊기'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: _connect, child: const Text('다시 연결'))),
          ],
        ),
        if (canManageCameras)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!HomeStore.instance.ready) TextButton(onPressed: _share, child: const Text('카메라 QR 공유')),
                TextButton(
                  onPressed: _confirmUnpair,
                  child: const Text('연동 해제', style: TextStyle(color: TossColors.ink500)),
                ),
              ],
            ),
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
