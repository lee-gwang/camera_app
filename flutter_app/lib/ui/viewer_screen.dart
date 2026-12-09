import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../native/native_bridge.dart';
import 'cat_scene.dart';
import 'family_card.dart';
import 'record_screen.dart';
import 'live_view_card.dart';

/// 내 폰(뷰어 역할) 화면: 실시간 보기 + 폰마다 다른 잠금화면·떠다니는 고양이 기능.
class ViewerScreen extends StatelessWidget {
  const ViewerScreen({super.key, required this.onChangeRole});

  final VoidCallback onChangeRole;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('냥캠 🧀', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              const StatusBanner(),
              const SizedBox(height: 16),
              const LiveViewCard(),
              const SizedBox(height: 16),
              const FamilyCard(),
              const SizedBox(height: 16),
              if (Platform.isAndroid) ...const [
                _AndroidStatusSection(),
              ] else ...const [
                _LiveActivityCard(),
                SizedBox(height: 16),
                _PipCard(),
              ],
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(onPressed: onChangeRole, child: const Text('역할 바꾸기')),
              ),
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

  // 설정 화면(권한)에서 돌아오면 다시 읽는다.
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 2,
                    child: ColoredBox(
                      color: const Color(0xFFFFB238),
                      // 감지 중일 땐 목업처럼 실시간으로 움직이는 고양이 장면을 보여준다.
                      child: s.detected
                          ? AnimatedCatScene(confidence: s.confidence, cameraLabel: s.cameraName)
                          : snapshot != null && File(snapshot).existsSync()
                              ? Image.file(
                                  File(snapshot),
                                  key: ValueKey(s.snapshotVersion),
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                )
                              : const Center(child: Text('아직 스냅샷이 없어요')),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  s.detected ? '🐱 치즈 감지 중 (${s.cameraName})' : '💤 자리 비움',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text('마지막 목격: ${relativeTimeText(s.lastSeenMillis)}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🐱 떠다니는 치즈', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 6),
                Text(
                  '다른 앱을 쓰는 동안에도 치즈 캠 창이 화면 위를 돌아다녀요. 끌어서 옮기고, 탭하면 앱이 열리고, 길게 누르면 꺼져요.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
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
                          // 권한이 없으면 설정 화면이 열리고 false (돌아오면 다시 누른다).
                          final started = await NativeBridge.startFloatingCat();
                          if (mounted && started) setState(() => _floating = true);
                        },
                        child: const Text('띄우기'),
                      ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('테스트 (카메라 연결 전)', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              onPressed: () async {
                await NativeBridge.reportDetection(true);
                _refresh();
              },
              child: const Text('치즈 감지됨'),
            ),
            OutlinedButton(
              onPressed: () async {
                await NativeBridge.reportDetection(false);
                _refresh();
              },
              child: const Text('자리 비움'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('잠금화면 실시간 알림', style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: const Text('Android 16 이상은 상태 표시줄 칩(Live Update)으로 표시돼요'),
          value: s.liveUpdateEnabled,
          onChanged: (on) async {
            await NativeBridge.setLiveUpdateEnabled(on);
            _refresh();
          },
        ),
        if (s.liveUpdateEnabled && !_canPromote)
          OutlinedButton(onPressed: NativeBridge.openNotificationSettings, child: const Text('Live Update 허용하러 가기')),
        OutlinedButton(onPressed: NativeBridge.pinWidget, child: const Text('홈 화면에 위젯 추가')),
      ],
    );
  }
}

/// iOS: 잠금화면·다이나믹 아일랜드 Live Activity (테스트, 네이티브 CatLiveActivityDemo).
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
      _message = err ?? '홈으로 나가서 잠금화면·다이나믹 아일랜드를 보세요 🐱 (앱을 위로 밀어 완전히 끄면 멈춰요)';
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
        title: '🐱 라이브 액티비티 (테스트)',
        description: '실제 감지 대신 귀여운 치즈를 잠금화면·다이나믹 아일랜드에 띄워요.',
        message: _message,
        children: [
          if (_running) ...[
            FilledButton(onPressed: NativeBridge.toggleLiveActivityNap, child: const Text('놀기/낮잠')),
            OutlinedButton(onPressed: _stop, child: const Text('끄기')),
          ] else
            FilledButton(onPressed: _start, child: const Text('띄우기')),
        ],
      );
}

/// iOS: 다른 앱 위에 떠 있는 치즈 (PIP 창, 네이티브 FloatingCat).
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
        title: '🐾 떠다니는 치즈 (테스트)',
        description: '다른 앱을 쓸 때도 치즈가 작은 창으로 화면 위에 떠 있어요. 창은 끌어서 옮기거나 가장자리로 밀어 숨길 수 있어요.',
        message: _message,
        preview: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          // PIP는 화면에 붙어 있는 레이어에서만 시작할 수 있다 → 네이티브 미리보기 뷰를 그대로 띄운다.
          child: const AspectRatio(
            aspectRatio: 2,
            child: UiKitView(viewType: 'catcam/pip-preview', creationParamsCodec: StandardMessageCodec()),
          ),
        ),
        children: [
          FilledButton(onPressed: _toggle, child: Text(_active ? '창 닫기' : '띄우기 (또는 홈으로 나가면 자동)')),
        ],
      );
}

class _IosCard extends StatelessWidget {
  const _IosCard({required this.title, required this.description, required this.children, this.message, this.preview});

  final String title;
  final String description;
  final List<Widget> children;
  final String? message;
  final Widget? preview;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 6),
              Text(description, style: Theme.of(context).textTheme.bodySmall),
              if (preview != null) ...[const SizedBox(height: 10), preview!],
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: children),
              if (message != null) ...[const SizedBox(height: 6), Text(message!, style: const TextStyle(fontSize: 12))],
            ],
          ),
        ),
      );
}
