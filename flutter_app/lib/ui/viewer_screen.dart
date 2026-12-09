import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../native/native_bridge.dart';
import 'cat_scene.dart';
import 'family_card.dart';
import 'live_view_card.dart';
import 'record_screen.dart';
import 'toss_design.dart';

/// 내 폰(뷰어 역할) 화면: 실시간 보기 + 가족 + 잠금화면·떠다니는 치즈 기능.
class ViewerScreen extends StatelessWidget {
  const ViewerScreen({super.key, required this.onChangeRole});

  final VoidCallback onChangeRole;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TossColors.pageBg,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: TossColors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: const TossGraphic(TossGraphicKind.catMascot, size: 30),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      '냥캠',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: TossColors.ink900,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onChangeRole,
                    style: TextButton.styleFrom(
                      backgroundColor: TossColors.white,
                      foregroundColor: TossColors.ink600,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                    ),
                    child: const Text('역할 바꾸기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const StatusBanner(),
              const SizedBox(height: 14),
              const LiveViewCard(),
              const SizedBox(height: 14),
              const FamilyCard(),
              const SizedBox(height: 14),
              if (Platform.isAndroid) ...const [
                _AndroidStatusSection(),
              ] else ...const [
                _LiveActivityCard(),
                SizedBox(height: 14),
                _PipCard(),
              ],
            ],
          ),
        ),
      );
}

/// 안드로이드: 감지 상태 카드, 테스트 버튼, Live Update, 위젯, 떠다니는 고양이.
class _AndroidStatusSection extends StatefulWidget {
  const _AndroidStatusSection();

  @override
  State<_AndroidStatusSection> createState() => _AndroidStatusSectionState();
}

class _AndroidStatusSectionState extends State<_AndroidStatusSection> with WidgetsBindingObserver {
  CatStatus _status = const CatStatus();
  bool _canPromote = true;
  bool _floating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.requestNotificationPermission();
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = await NativeBridge.status();
    final p = await NativeBridge.canPostPromoted();
    final f = await NativeBridge.floatingCatRunning();
    if (!mounted) return;
    setState(() {
      _status = s;
      _canPromote = p;
      _floating = f;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    final snapshot = s.snapshotPath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 2,
                    child: ColoredBox(
                      color: TossColors.tileGray,
                      child: s.detected
                          ? AnimatedCatScene(confidence: s.confidence, cameraLabel: s.cameraName)
                          : snapshot != null && File(snapshot).existsSync()
                              ? Image.file(
                                  File(snapshot),
                                  key: ValueKey(s.snapshotVersion),
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                )
                              : const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    TossGraphic(TossGraphicKind.statusSleep, size: 36),
                                    SizedBox(height: 8),
                                    Text(
                                      '아직 스냅샷이 없어요',
                                      style: TextStyle(color: TossColors.ink500, fontSize: 13.5),
                                    ),
                                  ],
                                ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    TossGraphic(
                      s.detected ? TossGraphicKind.catMascot : TossGraphicKind.statusSleep,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.detected ? '치즈 감지 중 (${s.cameraName})' : '자리 비움',
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: TossColors.ink900,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: s.detected ? TossColors.greenSoft : TossColors.tileGray,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        s.detected ? '감지됨' : '대기',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: s.detected ? TossColors.green : TossColors.ink500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '마지막 목격 · ${relativeTimeText(s.lastSeenMillis)}',
                  style: const TextStyle(fontSize: 13, color: TossColors.ink500),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    TossGraphic(TossGraphicKind.floatingPip, size: 24),
                    SizedBox(width: 8),
                    Text(
                      '떠다니는 치즈',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16.5, color: TossColors.ink900),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  '다른 앱을 쓰는 동안에도 작은 창이 화면 위에 떠 있어요. 끌어서 옮기고, 탭하면 앱이 열리고, 길게 누르면 닫혀요.',
                  style: TextStyle(fontSize: 13.5, color: TossColors.ink500, height: 1.45),
                ),
                const SizedBox(height: 12),
                _floating
                    ? OutlinedButton(
                        onPressed: () async {
                          await NativeBridge.stopFloatingCat();
                          _refresh();
                        },
                        child: const Text('끄기'),
                      )
                    : FilledButton(
                        onPressed: () async {
                          final started = await NativeBridge.startFloatingCat();
                          if (mounted && started) setState(() => _floating = true);
                        },
                        child: const Text('띄우기'),
                      ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    TossGraphic(TossGraphicKind.liveActivity, size: 24),
                    SizedBox(width: 8),
                    Text(
                      '잠금화면·위젯 설정',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16.5, color: TossColors.ink900),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('잠금화면 실시간 알림', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  subtitle: const Text(
                    'Android 16 이상은 상태 표시줄 칩(Live Update)으로 표시돼요',
                    style: TextStyle(fontSize: 13, color: TossColors.ink500),
                  ),
                  value: s.liveUpdateEnabled,
                  onChanged: (on) async {
                    await NativeBridge.setLiveUpdateEnabled(on);
                    _refresh();
                  },
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (s.liveUpdateEnabled && !_canPromote)
                      FilledButton(
                        onPressed: NativeBridge.openNotificationSettings,
                        child: const Text('Live Update 허용하기'),
                      ),
                    OutlinedButton(onPressed: NativeBridge.pinWidget, child: const Text('홈 화면에 위젯 추가')),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(height: 1),
                ),
                const Text('감지 미리보기 테스트', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: TossColors.ink500)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          await NativeBridge.reportDetection(false);
                          _refresh();
                        },
                        child: const Text('자리 비움'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          await NativeBridge.reportDetection(true);
                          _refresh();
                        },
                        child: const Text('치즈 감지됨'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// iOS: 잠금화면·다이나믹 아일랜드 Live Activity.
class _LiveActivityCard extends StatefulWidget {
  const _LiveActivityCard();

  @override
  State<_LiveActivityCard> createState() => _LiveActivityCardState();
}

class _LiveActivityCardState extends State<_LiveActivityCard> {
  bool _running = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    NativeBridge.liveActivityRunning().then((r) {
      if (mounted) setState(() => _running = r);
    });
  }

  Future<void> _start() async {
    final err = await NativeBridge.startLiveActivity();
    final running = await NativeBridge.liveActivityRunning();
    if (!mounted) return;
    setState(() {
      _running = running;
      _message = err ?? '홈으로 나가서 잠금화면·다이나믹 아일랜드를 확인해 보세요 (앱을 완전히 종료하면 멈춰요)';
    });
  }

  Future<void> _stop() async {
    await NativeBridge.stopLiveActivity();
    if (mounted) {
      setState(() {
        _running = false;
        _message = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _IosCard(
        graphic: TossGraphicKind.liveActivity,
        title: '라이브 액티비티',
        description: '잠금화면과 다이나믹 아일랜드에서 치즈 상태를 실시간으로 보여줘요.',
        message: _message,
        children: [
          if (_running) ...[
            OutlinedButton(onPressed: _stop, child: const Text('끄기')),
            FilledButton(onPressed: NativeBridge.toggleLiveActivityNap, child: const Text('놀기 / 낮잠 전환')),
          ] else
            FilledButton(onPressed: _start, child: const Text('띄우기')),
        ],
      );
}

/// iOS: 다른 앱 위에 떠 있는 치즈 (PIP 창).
class _PipCard extends StatefulWidget {
  const _PipCard();

  @override
  State<_PipCard> createState() => _PipCardState();
}

class _PipCardState extends State<_PipCard> with WidgetsBindingObserver {
  bool _active = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final a = await NativeBridge.pipActive();
    if (mounted) setState(() => _active = a);
  }

  Future<void> _toggle() async {
    final m = await NativeBridge.togglePip();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final a = await NativeBridge.pipActive();
    if (mounted) {
      setState(() {
        _message = m;
        _active = a;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _IosCard(
        graphic: TossGraphicKind.floatingPip,
        title: '떠다니는 치즈',
        description: '다른 앱을 쓸 때도 작은 창으로 화면 위에 떠 있어요. 끌어서 옮기거나 가장자리로 밀어 숨길 수 있어요.',
        message: _message,
        preview: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: const AspectRatio(
            aspectRatio: 2,
            child: UiKitView(viewType: 'catcam/pip-preview', creationParamsCodec: StandardMessageCodec()),
          ),
        ),
        children: [
          _active
              ? OutlinedButton(onPressed: _toggle, child: const Text('창 닫기'))
              : FilledButton(onPressed: _toggle, child: const Text('띄우기')),
        ],
      );
}

class _IosCard extends StatelessWidget {
  const _IosCard({
    required this.graphic,
    required this.title,
    required this.description,
    required this.children,
    this.message,
    this.preview,
  });

  final TossGraphicKind graphic;
  final String title;
  final String description;
  final List<Widget> children;
  final String? message;
  final Widget? preview;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TossGraphic(graphic, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16.5, color: TossColors.ink900),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(description, style: const TextStyle(fontSize: 13.5, color: TossColors.ink500, height: 1.45)),
              if (preview != null) ...[const SizedBox(height: 12), preview!],
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: children),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(message!, style: const TextStyle(fontSize: 12.5, color: TossColors.ink500)),
              ],
            ],
          ),
        ),
      );
}
