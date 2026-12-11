import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app_config.dart';
import '../native/native_bridge.dart';
import '../pairing/pairing_store.dart';
import 'cat_scene.dart';
import 'toss_design.dart';

/// 설정 → 기능 켜기 · 끄기 상세 화면.
/// 각 기능을 하나씩 켜고 끌 수 있고, 설명 옆 `(i)` 버튼을 누르면 맥북 설정처럼
/// 움직이는 시각적 데모 카드가 화면 위에 플로팅되어 어떤 기능인지 직관적으로 보여준다.
class FeatureSettingsScreen extends StatefulWidget {
  const FeatureSettingsScreen({super.key});

  @override
  State<FeatureSettingsScreen> createState() => _FeatureSettingsScreenState();
}

class _FeatureSettingsScreenState extends State<FeatureSettingsScreen> with WidgetsBindingObserver {
  final pairing = PairingStore.instance;

  // 안드로이드 네이티브 상태
  CatStatus _androidStatus = const CatStatus();
  bool _canPromote = true;
  bool _floating = false;
  CatAnimMode _animMode = CatAnimMode.play;

  // 아이폰 네이티브 상태 (떠다니는 치즈는 iOS 미지원이므로 항상 꺼짐/비활성화)
  bool _iosLiveSupported = true;
  bool _iosLiveRunning = false;
  String? _iosLiveMsg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshNative();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshNative();
  }

  Future<void> _refreshNative() async {
    if (Platform.isAndroid) {
      final s = await NativeBridge.status();
      final p = await NativeBridge.canPostPromoted();
      final f = await NativeBridge.floatingCatRunning();
      if (!mounted) return;
      setState(() {
        _androidStatus = s;
        _canPromote = p;
        _floating = f;
        _animMode = CatAnimMode.fromKey(s.animMode);
      });
    } else {
      final supported = await NativeBridge.supportsLiveActivity();
      final r = supported ? await NativeBridge.liveActivityRunning() : false;
      if (!mounted) return;
      setState(() {
        _iosLiveSupported = supported;
        _iosLiveRunning = r;
      });
    }
  }

  Future<void> _selectAnimMode(CatAnimMode mode) async {
    setState(() => _animMode = mode);
    await NativeBridge.setAnimMode(mode.key);
    if (Platform.isAndroid) _refreshNative();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TossColors.white,
        appBar: AppBar(
          title: const Text('기능 켜기 · 끄기'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: pairing,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: Text(
                    '원하는 기능만 골라 켜거나 끌 수 있어요. 각 설명 옆 정보(i)를 누르면 작동 모습을 미리 볼 수 있어요.',
                    style: TextStyle(fontSize: 13.5, color: TossColors.ink500, height: 1.45),
                  ),
                ),

                // 1. 개발자 AI 모드 (테스트/dev 빌드에서만 노출, 정식 prod 빌드에서는 자동 숨김)
                if (AppConfig.showDevTools) ...[
                  _FeatureToggleCard(
                    graphic: TossGraphicKind.previewSpark,
                    title: '개발자 AI 모드',
                    badgeText: 'DEV',
                    subtitle: pairing.aiDeveloperMode
                        ? '켜짐 · 카메라 AI 감지만 고양이에 반영 (미감지 시 산책)'
                        : '카메라 AI가 행동을 인식할 때만 연결해요 (미감지 시 산책)',
                    value: pairing.aiDeveloperMode,
                    onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.aiDev),
                    onChanged: (on) {
                      pairing.setAiDeveloperMode(on);
                      _refreshNative();
                    },
                  ),
                  const SizedBox(height: 12),
                ],

                // 2. AI 행동 자동 인식
                _FeatureToggleCard(
                  graphic: TossGraphicKind.previewSpark,
                  title: 'AI 행동 자동 인식',
                  subtitle: pairing.aiEnabled
                      ? '카메라가 낮잠·놀이를 자동으로 구분해 기록해요'
                      : '꺼짐 · 잠·놀기·산책·병원을 직접 눌러 기록해요',
                  value: pairing.aiEnabled,
                  onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.aiAuto),
                  onChanged: (on) => pairing.setAiEnabled(on),
                ),
                const SizedBox(height: 12),

                // 2. 행동 푸시 알림 (고양이가 새 행동을 시작할 때마다 알림)
                _FeatureToggleCard(
                  graphic: TossGraphicKind.pushBell,
                  title: '행동 푸시 알림',
                  subtitle: pairing.behaviorNotifEnabled
                      ? '켜짐 · 치즈가 새 행동을 시작할 때마다 알림을 받아요'
                      : '치즈가 놀거나 자는 등 행동을 바꿀 때마다 알려줘요',
                  value: pairing.behaviorNotifEnabled,
                  onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.behaviorPush),
                  onChanged: (on) => pairing.setBehaviorNotifEnabled(on),
                ),
                const SizedBox(height: 12),

                // 3. 떠다니는 치즈 (안드로이드: 지원 / 아이폰: 미지원·항상 꺼짐·눌러지지 않음)
                if (Platform.isAndroid) ...[
                  _FeatureToggleCard(
                    graphic: TossGraphicKind.floatingPip,
                    title: '떠다니는 치즈',
                    subtitle: _floating
                        ? '켜짐 · 다른 앱 위 한자리에 배경 없이 떠 있어요'
                        : '다른 앱을 쓰는 동안 치즈를 화면 위에 띄워요',
                    value: _floating,
                    onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.floatingCat),
                    onChanged: (on) async {
                      if (on) {
                        final started = await NativeBridge.startFloatingCat();
                        if (mounted && started) setState(() => _floating = true);
                      } else {
                        await NativeBridge.stopFloatingCat();
                        _refreshNative();
                      }
                    },
                    footer: _floating
                        ? _AnimModeSelectorInline(
                            current: (AppConfig.showDevTools && pairing.aiDeveloperMode)
                                ? CatAnimMode.fromKey(_androidStatus.animMode)
                                : _animMode,
                            aiEnabled: pairing.aiEnabled,
                            aiDeveloperMode: AppConfig.showDevTools && pairing.aiDeveloperMode,
                            onSelect: _selectAnimMode,
                          )
                        : null,
                  ),
                ] else ...[
                  _FeatureToggleCard(
                    graphic: TossGraphicKind.floatingPip,
                    title: '떠다니는 치즈',
                    subtitle: '아이폰에서는 사용할 수 없어요 (시스템 미지원)',
                    badgeText: '미지원',
                    value: false,
                    enabled: false,
                    onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.floatingCat),
                    onChanged: null,
                  ),
                ],
                const SizedBox(height: 12),

                // 3. 잠금화면 실시간 현황 / 알림
                if (Platform.isAndroid) ...[
                  _FeatureToggleCard(
                    graphic: TossGraphicKind.liveActivity,
                    title: '잠금화면 실시간 알림',
                    subtitle: _androidStatus.liveUpdateEnabled
                        ? '켜짐 · 안드로이드 버전·기기 설정에 따라 잠금화면 알림 카드 또는 상단 상태 칩으로 다르게 보일 수 있어요'
                        : '꺼짐 · 안드로이드 버전·기기 설정에 따라 잠금화면 알림 카드 또는 상단 상태 칩으로 다르게 보일 수 있어요',
                    value: _androidStatus.liveUpdateEnabled,
                    onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.lockScreen),
                    onChanged: (on) async {
                      if (on) {
                        var status = await Permission.notification.status;
                        if (!status.isGranted) {
                          status = await Permission.notification.request();
                        }
                        if (!status.isGranted) {
                          await NativeBridge.openNotificationSettings();
                          return;
                        }
                      }
                      await NativeBridge.setLiveUpdateEnabled(on);
                      _refreshNative();
                    },
                    footer: _androidStatus.liveUpdateEnabled
                        ? Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: NativeBridge.openNotificationSettings,
                                child: Text(
                                  _canPromote ? '잠금화면 알림 설정 열기' : '상태 칩 표시 권한 허용하기',
                                ),
                              ),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),

                  // 4. 안드로이드 홈 화면 위젯
                  _FeatureActionCard(
                    graphic: TossGraphicKind.widgetGrid,
                    title: '홈 화면 위젯',
                    subtitle: '바탕화면에 냥캠 상태 위젯을 바로 고정해요',
                    buttonLabel: '위젯 추가',
                    onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.homeWidget),
                    onAction: NativeBridge.pinWidget,
                  ),
                  if (AppConfig.showDevTools) ...[
                    const SizedBox(height: 12),

                    // 5. 안드로이드 감지 장면 미리보기 (테스트/dev 빌드 전용)
                    _FeatureActionCard(
                      graphic: TossGraphicKind.catMascot,
                      title: '감지 장면 테스트',
                      subtitle: _androidStatus.detected ? '현재 치즈 감지 상태로 표시 중이에요' : '현재 자리 비움 상태로 표시 중이에요',
                      buttonLabel: '미리보기',
                      onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.lockScreen),
                      onAction: () => _showAndroidPreviewSheet(context),
                    ),
                  ],
                ] else if (!_iosLiveSupported) ...[
                  _FeatureToggleCard(
                    graphic: TossGraphicKind.liveActivity,
                    title: '잠금화면 실시간 현황',
                    subtitle: 'iOS 16.2 이상에서만 사용할 수 있어요',
                    badgeText: '미지원',
                    value: false,
                    enabled: false,
                    onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.lockScreen),
                    onChanged: null,
                  ),
                ] else ...[
                  _FeatureToggleCard(
                    graphic: TossGraphicKind.liveActivity,
                    title: '잠금화면 실시간 현황',
                    subtitle: _iosLiveMsg ??
                        (_iosLiveRunning
                            ? '켜짐 · 잠금화면과 상단 아일랜드에 표시 중이에요'
                            : '잠금화면과 상단 아일랜드에 치즈를 실시간으로 띄워요'),
                    value: _iosLiveRunning,
                    onInfo: () => showFeatureInfoPreview(context, FeatureInfoKind.lockScreen),
                    onChanged: (on) async {
                      if (on) {
                        final err = await NativeBridge.startLiveActivity();
                        final running = await NativeBridge.liveActivityRunning();
                        if (!mounted) return;
                        setState(() {
                          _iosLiveRunning = running;
                          _iosLiveMsg = err ?? '홈으로 나가서 잠금화면을 확인해 보세요';
                        });
                      } else {
                        await NativeBridge.stopLiveActivity();
                        if (!mounted) return;
                        setState(() {
                          _iosLiveRunning = false;
                          _iosLiveMsg = null;
                        });
                      }
                    },
                    footer: AppConfig.showDevTools && _iosLiveRunning
                        ? Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: NativeBridge.toggleLiveActivityNap,
                                child: const Text('놀기 / 낮잠 자세 전환하기'),
                              ),
                            ),
                          )
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      );

  Future<void> _showAndroidPreviewSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final s = _androidStatus;
          final snapshot = s.snapshotPath;
          Future<void> toggle(bool detected) async {
            await NativeBridge.reportDetection(detected);
            await _refreshNative();
            if (ctx.mounted) setModalState(() {});
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '감지 장면 미리보기',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: TossColors.ink900),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AspectRatio(
                      aspectRatio: 2,
                      child: ColoredBox(
                        color: TossColors.tileGray,
                        child: s.detected
                            ? AnimatedCatScene(
                                confidence: s.confidence,
                                cameraLabel: s.cameraName,
                                mode: _animMode,
                              )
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
                                      Text('자리 비움 상태예요', style: TextStyle(color: TossColors.ink500, fontSize: 13.5)),
                                    ],
                                  ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '마지막 목격 · ${relativeTimeText(s.lastSeenMillis)}',
                    style: const TextStyle(fontSize: 13, color: TossColors.ink500),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => toggle(false),
                          child: const Text('자리 비움으로 전환'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => toggle(true),
                          child: const Text('치즈 감지됨으로 전환'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------- 개별 토글 / 액션 카드 ----------------

class _FeatureToggleCard extends StatelessWidget {
  const _FeatureToggleCard({
    required this.graphic,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onInfo,
    required this.onChanged,
    this.badgeText,
    this.enabled = true,
    this.footer,
  });

  final TossGraphicKind graphic;
  final String title;
  final String subtitle;
  final String? badgeText;
  final bool value;
  final bool enabled;
  final VoidCallback onInfo;
  final ValueChanged<bool>? onChanged;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final canToggle = enabled && onChanged != null;
    return Material(
      color: TossColors.tileGray,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Opacity(
                  opacity: enabled ? 1.0 : 0.45,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: TossColors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: TossGraphic(graphic, size: 28),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: enabled ? TossColors.ink900 : TossColors.ink500,
                                letterSpacing: -0.25,
                              ),
                            ),
                          ),
                          if (badgeText != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: TossColors.border,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badgeText!,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: TossColors.ink600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 2),
                          _InfoIconButton(onTap: onInfo),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 12.5, color: TossColors.ink500, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Switch(
                  value: enabled ? value : false,
                  onChanged: canToggle ? onChanged : null,
                ),
              ],
            ),
            ?footer,
          ],
        ),
      ),
    );
  }
}

class _FeatureActionCard extends StatelessWidget {
  const _FeatureActionCard({
    required this.graphic,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onInfo,
    required this.onAction,
  });

  final TossGraphicKind graphic;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onInfo;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: TossColors.tileGray,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: TossColors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: TossGraphic(graphic, size: 28),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: TossColors.ink900,
                      letterSpacing: -0.25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          subtitle,
                          style: const TextStyle(fontSize: 12.5, color: TossColors.ink500, height: 1.35),
                        ),
                      ),
                      const SizedBox(width: 4),
                      _InfoIconButton(onTap: onInfo),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              onPressed: onAction,
              child: Text(buttonLabel),
            ),
          ],
        ),
      );
}

class _InfoIconButton extends StatelessWidget {
  const _InfoIconButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              color: TossColors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.info_outline_rounded, size: 16, color: TossColors.ink500),
          ),
        ),
      );
}

class _AnimModeSelectorInline extends StatelessWidget {
  const _AnimModeSelectorInline({
    required this.current,
    required this.aiEnabled,
    this.aiDeveloperMode = false,
    required this.onSelect,
  });

  final CatAnimMode current;
  final bool aiEnabled;
  final bool aiDeveloperMode;
  final ValueChanged<CatAnimMode> onSelect;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: TossColors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 82,
                    height: 52,
                    child: AnimatedCatScene(mode: current, characterOnly: true),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '치즈 동작 · ${current.label}',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: TossColors.ink900),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          aiDeveloperMode
                              ? '개발자 AI 모드 켜짐 · 카메라 AI 감지 시 자동 전환 (미감지 시 산책)'
                              : aiEnabled
                                  ? 'AI가 낮잠·놀이를 자동 전환하고, 산책·병원도 직접 고를 수 있어요'
                                  : '원하는 동작을 직접 골라 화면에 띄울 수 있어요',
                          style: const TextStyle(fontSize: 11.5, color: TossColors.ink500, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Column(
                children: [
                  for (var r = 0; r < CatAnimMode.values.length; r += 4) ...[
                    if (r > 0) const SizedBox(height: 6),
                    Row(
                      children: [
                        for (var i = r; i < r + 4 && i < CatAnimMode.values.length; i++) ...[
                          if (i > r) const SizedBox(width: 6),
                          Expanded(
                            child: Material(
                              color: current == CatAnimMode.values[i] ? TossColors.blue : TossColors.tileGray,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: aiDeveloperMode ? null : () => onSelect(CatAnimMode.values[i]),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                                  child: Text(
                                    CatAnimMode.values[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: current == CatAnimMode.values[i] ? TossColors.white : TossColors.ink700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
}

// ---------------- macOS 설정 스타일 움직이는 플로팅 (i) 설명 모달 ----------------

enum FeatureInfoKind { aiDev, aiAuto, behaviorPush, floatingCat, lockScreen, homeWidget }

Future<void> showFeatureInfoPreview(BuildContext context, FeatureInfoKind kind) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '닫기',
      barrierColor: Colors.black.withValues(alpha: 0.48),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (ctx, _, _) => _FeatureInfoFloatingDialog(kind: kind),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
        return FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(curved), child: child),
        );
      },
    );

class _FeatureInfoFloatingDialog extends StatefulWidget {
  const _FeatureInfoFloatingDialog({required this.kind});
  final FeatureInfoKind kind;

  @override
  State<_FeatureInfoFloatingDialog> createState() => _FeatureInfoFloatingDialogState();
}

class _FeatureInfoFloatingDialogState extends State<_FeatureInfoFloatingDialog> with SingleTickerProviderStateMixin {
  late final _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (title, badge, desc, note) = switch (widget.kind) {
      FeatureInfoKind.aiDev => (
          '개발자 AI 모드',
          'AI 1:1 연동',
          '켜 두면 카메라 폰 AI가 실제 행동을 감지한 동안만 잠자기·놀이·목욕 등 고양이 자세가 바뀌어요. 감지되지 않은 기본 대기 상태에서는 산책 모습으로 보여요.',
          '나중에 미감지(대기) 전용 기본 자세 이미지를 추가할 예정이에요.',
        ),
      FeatureInfoKind.aiAuto => (
          'AI 행동 자동 인식',
          '공기계 온디바이스',
          '카메라가 치즈의 움직임을 살펴보고 낮잠·놀이를 자동으로 구분해 기록 탭에 남겨요. 산책·병원은 직접 눌러 기록할 수 있어요.',
          null,
        ),
      FeatureInfoKind.behaviorPush => (
          '행동 푸시 알림',
          '실시간 행동 알림',
          '치즈가 장난감을 가지고 놀기 시작하거나 방석에서 잠드는 등 새로운 행동이 감지될 때마다 휴대폰 푸시 알림으로 바로 알려드려요.',
          '알림 발송 기능은 추후 업데이트로 연결될 예정이에요.',
        ),
      FeatureInfoKind.floatingCat => (
          '떠다니는 치즈',
          Platform.isAndroid ? '다른 앱 위 표시' : '안드로이드 전용',
          '핸드폰 바탕화면이나 다른 앱을 쓰는 중에도 네모난 배경 없이 산책하는 치즈가 화면 위 한자리에 떠 있어요.',
          Platform.isIOS ? '아이폰에서는 시스템 정책상 바탕화면·다른 앱 위 오버레이를 지원하지 않아 꺼져 있어요.' : null,
        ),
      FeatureInfoKind.lockScreen => (
          Platform.isAndroid ? '잠금화면 실시간 알림' : '잠금화면 실시간 현황',
          Platform.isAndroid ? '잠금화면 · 상태 칩' : '잠금화면 · 아일랜드',
          Platform.isAndroid
              ? '폰을 잠가 두어도 잠금화면과 상단 상태 표시줄에서 치즈가 지금 무엇을 하는지 실시간으로 확인할 수 있어요.'
              : '폰을 잠가 두어도 잠금화면과 다이나믹 아일랜드에서 치즈 상태와 경과 시간을 바로 확인할 수 있어요.',
          null,
        ),
      FeatureInfoKind.homeWidget => (
          '홈 화면 위젯',
          '바탕화면 고정',
          '앱을 열지 않아도 휴대폰 홈 화면에 냥캠 상태 카드와 최근 장면을 붙여 두고 한눈에 살펴볼 수 있어요.',
          null,
        ),
    };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 348),
        child: Material(
          color: TossColors.white,
          borderRadius: BorderRadius.circular(28),
          elevation: 18,
          shadowColor: Colors.black.withValues(alpha: 0.22),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // macOS 시스템 설정처럼 움직이는 시각적 프리뷰 스테이지
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: AnimatedBuilder(
                      animation: _ctrl,
                      builder: (context, _) => _buildStage(widget.kind, _ctrl.value),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: TossColors.blueSoft,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        badge,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: TossColors.blueText),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: TossColors.ink900,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  desc,
                  style: const TextStyle(fontSize: 13.5, color: TossColors.ink600, height: 1.5),
                ),
                if (note != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: TossColors.amberSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      note,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF9A5700)),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('확인'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStage(FeatureInfoKind kind, double t) => switch (kind) {
        FeatureInfoKind.aiDev || FeatureInfoKind.aiAuto => _AiPreviewStage(t: t),
        FeatureInfoKind.behaviorPush => _BehaviorPushPreviewStage(t: t),
        FeatureInfoKind.floatingCat => _FloatingPreviewStage(t: t),
        FeatureInfoKind.lockScreen => _LockScreenPreviewStage(t: t),
        FeatureInfoKind.homeWidget => _WidgetPreviewStage(t: t),
      };
}

/// 프리뷰 1: AI가 카메라 장면을 보고 자동으로 상태를 태그해 기록에 남기는 모습
class _AiPreviewStage extends StatelessWidget {
  const _AiPreviewStage({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final sleeping = t >= 0.5;
    final scanX = (t * 2) % 1.0;
    return Container(
      color: const Color(0xFF181F29),
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AnimatedCatScene(
                    mode: sleeping ? CatAnimMode.sleep : CatAnimMode.play,
                    confidence: sleeping ? 96 : 98,
                    cameraLabel: '거실',
                  ),
                ),
                // AI 스캔 선
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment(-1 + scanX * 2, 0),
                    widthFactor: 0.06,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            TossColors.blue.withValues(alpha: 0.35),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: TossColors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: TossColors.blueSoft, borderRadius: BorderRadius.circular(6)),
                  child: const Text('AI', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: TossColors.blueText)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sleeping ? '지금 자는 중 · 자동 기록됨' : '지금 집에서 노는 중 · 자동 기록됨',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: TossColors.ink900),
                  ),
                ),
                Text(
                  sleeping ? '방금' : '14:20',
                  style: const TextStyle(fontSize: 11, color: TossColors.ink500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 프리뷰 1-2: 치즈가 새 행동을 할 때마다 상단 푸시 알림 배너가 내려오는 모습
class _BehaviorPushPreviewStage extends StatelessWidget {
  const _BehaviorPushPreviewStage({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final secondEvent = t >= 0.5;
    final phase = (t * 2) % 1.0;
    final slideY = phase < 0.18 ? -42 * (1 - phase / 0.18) : 0.0;
    final opacity = phase < 0.12 ? phase / 0.12 : 1.0;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEAF2FF), Color(0xFFF3F6FA)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        children: [
          const Row(
            children: [
              Text('9:41', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: TossColors.ink900)),
              Spacer(),
              Icon(Icons.wifi_rounded, size: 13, color: TossColors.ink700),
              SizedBox(width: 4),
              Icon(Icons.battery_full_rounded, size: 14, color: TossColors.ink700),
            ],
          ),
          const SizedBox(height: 10),
          Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, slideY),
              child: Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: TossColors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 4))],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: TossColors.amberSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: const TossGraphic(TossGraphicKind.catMascot, size: 24),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Text('냥캠', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: TossColors.ink700)),
                              Spacer(),
                              Text('방금', style: TextStyle(fontSize: 10.5, color: TossColors.ink500)),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            secondEvent ? '치즈가 방석 위에서 잠들었어요' : '치즈가 장난감이랑 놀기 시작했어요',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: TossColors.ink900),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final app in const [
                (Color(0xFF3182F6), Icons.chat_bubble_rounded),
                (Color(0xFF2EB875), Icons.phone_rounded),
                (Color(0xFFFF9F2E), Icons.photo_rounded),
                (Color(0xFF6B7CFF), Icons.explore_rounded),
              ])
                Container(
                  width: 32,
                  height: 32,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(color: app.$1.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
                  child: Icon(app.$2, size: 17, color: app.$1),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 프리뷰 2: 앱 아이콘들이 있는 핸드폰 바탕화면 위에서 산책하는 치즈가 떠다니는 모습
class _FloatingPreviewStage extends StatelessWidget {
  const _FloatingPreviewStage({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final apps = const [
      (Color(0xFF3182F6), Icons.chat_bubble_rounded, '메시지'),
      (Color(0xFF2EB875), Icons.map_rounded, '지도'),
      (Color(0xFFFF9F2E), Icons.photo_library_rounded, '사진'),
      (Color(0xFFF05650), Icons.calendar_today_rounded, '캘린더'),
      (Color(0xFF6B7CFF), Icons.music_note_rounded, '음악'),
      (Color(0xFF333D4B), Icons.camera_alt_rounded, '카메라'),
      (Color(0xFFFFB82E), Icons.lightbulb_rounded, '메모'),
      (Color(0xFF4DA3FF), Icons.cloud_rounded, '날씨'),
    ];
    final hoverY = (t < 0.5 ? t * 2 : (1 - t) * 2) * 3.0;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDCEBFF), Color(0xFFEAF6F0), Color(0xFFF4F6FA)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Stack(
        children: [
          Column(
            children: [
              // 상단 상태바
              const Row(
                children: [
                  Text('9:41', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: TossColors.ink900)),
                  Spacer(),
                  Icon(Icons.signal_cellular_alt_rounded, size: 12, color: TossColors.ink700),
                  SizedBox(width: 3),
                  Icon(Icons.wifi_rounded, size: 12, color: TossColors.ink700),
                  SizedBox(width: 3),
                  Icon(Icons.battery_full_rounded, size: 13, color: TossColors.ink700),
                ],
              ),
              const SizedBox(height: 8),
              // 바탕화면 앱 아이콘 4x2 그리드
              Expanded(
                child: GridView.count(
                  crossAxisCount: 4,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.95,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final app in apps)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: app.$1,
                              borderRadius: BorderRadius.circular(9),
                              boxShadow: [BoxShadow(color: app.$1.withValues(alpha: 0.25), blurRadius: 4, offset: const Offset(0, 2))],
                            ),
                            child: Icon(app.$2, size: 16, color: Colors.white),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            app.$3,
                            style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w600, color: TossColors.ink700),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              // 하단 독(Dock) 바
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final c in const [Color(0xFF2EB875), Color(0xFF3182F6), Color(0xFFFF9F2E), Color(0xFF6B7CFF)])
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(color: c.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(6)),
                      ),
                  ],
                ),
              ),
            ],
          ),
          // 바탕화면 앱들 위 한자리에 배경 없이 떠서 산책 걸어다니는 치즈
          Positioned(
            right: 8,
            bottom: 22 + hoverY,
            child: const SizedBox(
              width: 126,
              height: 80,
              child: AnimatedCatScene(mode: CatAnimMode.walk, characterOnly: true),
            ),
          ),
          Positioned(
            left: 2,
            bottom: 34,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: TossColors.ink900.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Text(
                '바탕화면 위 · 산책하는 치즈',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: TossColors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 프리뷰 3: 잠금화면과 상단 아일랜드에 실시간 치즈 카드가 뜨는 모습
class _LockScreenPreviewStage extends StatelessWidget {
  const _LockScreenPreviewStage({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final sec = (t * 4).floor();
    final pulse = (t * 4) % 1.0 < 0.6;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF192231), Color(0xFF27344A)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: TossGraphic(TossGraphicKind.catMascot, size: 14),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: pulse ? TossColors.red : TossColors.red.withValues(alpha: 0.35),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '03:1${2 + sec}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: TossColors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline_rounded, size: 11, color: Colors.white.withValues(alpha: 0.72)),
              const SizedBox(width: 4),
              Text(
                '12월 10일 목요일 · 잠금화면',
                style: TextStyle(fontSize: 10.5, color: Colors.white.withValues(alpha: 0.72), fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const Text(
            '09:41',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: TossColors.white, letterSpacing: -0.5, height: 1.15),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xE6191F28),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: const SizedBox(
                    width: 72,
                    height: 42,
                    child: AnimatedCatScene(mode: CatAnimMode.play),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '치즈가 장난감이랑 노는 중',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: TossColors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '거실 · 3분 1${2 + sec}초째',
                        style: TextStyle(fontSize: 10.5, color: Colors.white.withValues(alpha: 0.72)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(Icons.flashlight_on_rounded, size: 13, color: Colors.white.withValues(alpha: 0.55)),
              Container(width: 64, height: 3, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(99))),
              Icon(Icons.camera_alt_rounded, size: 13, color: Colors.white.withValues(alpha: 0.55)),
            ],
          ),
        ],
      ),
    );
  }
}

/// 프리뷰 4: 홈 화면 위젯 미리보기
class _WidgetPreviewStage extends StatelessWidget {
  const _WidgetPreviewStage({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final scale = 0.98 + (t < 0.5 ? t : 1 - t) * 0.04;
    return Container(
      color: TossColors.pageBg,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Transform.scale(
              scale: scale,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF191F28),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        TossGraphic(TossGraphicKind.catMascot, size: 16),
                        SizedBox(width: 5),
                        Text('냥캠 · 거실', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: const AnimatedCatScene(mode: CatAnimMode.play),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '치즈가 거실에 있어요',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final c in const [Color(0xFFE3E8EF), Color(0xFFDCE4EE), Color(0xFFE8F3FF), Color(0xFFE3E8EF)])
                  Container(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(10))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
