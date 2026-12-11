import 'dart:async';
import 'dart:ui';

import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_config.dart';
import 'firebase_options.dart';
import 'home/home_store.dart';
import 'native/native_bridge.dart';
import 'pairing/pair_info.dart';
import 'pairing/pairing_store.dart';
import 'rtc/rtc.dart';
import 'ui/achievement_screen.dart';
import 'ui/camera_screen.dart';
import 'ui/common.dart';
import 'ui/memories_screen.dart';
import 'ui/record_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/skin_screen.dart';
import 'ui/toss_design.dart';
import 'ui/viewer_screen.dart';
import 'usage/usage_log.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase가 안 되면 같은 와이파이(LAN) 연결만 쓴다.
  var firebaseReady = false;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    firebaseReady = true;
  } catch (e) {
    debugPrint('Firebase init failed, LAN only: $e');
  }
  if (firebaseReady) {
    await _initCrashlytics();
  }
  await Rtc.init();
  await PairingStore.instance.load();
  unawaited(NativeBridge.setViewerMode(PairingStore.instance.role == DeviceRole.viewer));
  unawaited(NativeBridge.setAiDeveloperMode(AppConfig.showDevTools && PairingStore.instance.aiDeveloperMode));
  unawaited(NativeBridge.setCatSkin(PairingStore.instance.catSkin));
  unawaited(NativeBridge.setCatBreed(PairingStore.instance.catBreed));
  unawaited(UsageLog.ensureSignedIn());
  if (PairingStore.instance.role == DeviceRole.viewer) _startHome();
  runApp(const CatCamApp());
}

final _messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Firebase Crashlytics 연동 (무료). 디버그 빌드에서는 수집을 끄고, 릴리스에서 Flutter/비동기 치명적 오류를 자동 수집한다.
Future<void> _initCrashlytics() async {
  try {
    final crashlytics = FirebaseCrashlytics.instance;
    await crashlytics.setCrashlyticsCollectionEnabled(AppConfig.crashlyticsEnabled);
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      crashlytics.recordFlutterFatalError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      crashlytics.recordError(error, stack, fatal: true);
      return true;
    };
  } catch (e) {
    debugPrint('Crashlytics init failed: $e');
  }
}
final _lightTheme = buildTossTheme();

bool _homeStarted = false;

/// 보는 폰: 집(가족) 연결 시작. 한 번만.
void _startHome() {
  if (_homeStarted) return;
  _homeStarted = true;
  HomeStore.instance.start().catchError((Object e) => debugPrint('HomeStore start failed: $e'));
}

/// 카메라 폰 / 역할 미지정 전환 시: 보는 폰 리스너 즉시 중지.
void _stopHome() {
  if (!_homeStarted) return;
  _homeStarted = false;
  HomeStore.instance.stop();
}

class CatCamApp extends StatefulWidget {
  const CatCamApp({super.key});

  @override
  State<CatCamApp> createState() => _CatCamAppState();
}

class _CatCamAppState extends State<CatCamApp> {
  final store = PairingStore.instance;
  StreamSubscription<Uri>? _links;

  @override
  void initState() {
    super.initState();
    // 카메라 폰 QR(catcam://pair?...)을 폰 기본 카메라 앱으로 찍어서 들어온 경우:
    // 이 기기를 뷰어로 정하고 그 카메라와 연동한다. (처음 실행 링크도 이 스트림으로 온다)
    _links = AppLinks().uriLinkStream.listen((uri) => _handlePairingLink(uri.toString()));
  }

  @override
  void dispose() {
    _links?.cancel();
    super.dispose();
  }

  /// 폰 기본 카메라로 냥캠 QR을 찍어서 들어온 경우: 카메라 연동 QR이나 가족 초대 QR.
  Future<void> _handlePairingLink(String link) async {
    if (PairInfo.parse(link) == null && HomeStore.parseInvite(link) == null && HomeStore.parsePcPairing(link) == null) return;
    store.setRole(DeviceRole.viewer);
    _startHome();
    // 초대 QR은 내 집이 준비된 뒤에 처리해야 한다 (로그인·집 읽기).
    for (var i = 0; i < 50 && HomeStore.instance.available && !HomeStore.instance.ready; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final err = await handleScannedLink(link, context: _messengerKey.currentContext);
    _messengerKey.currentState?.showSnackBar(SnackBar(content: Text(err ?? '연결했어요')));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '냥캠',
        scaffoldMessengerKey: _messengerKey,
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.light,
        theme: _lightTheme,
        home: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            void changeRole() {
              _stopHome();
              store.setRole(DeviceRole.unset);
            }
            return switch (store.role) {
              DeviceRole.unset => RoleSelectScreen(onSelect: (r) {
                  store.setRole(r);
                  if (r == DeviceRole.viewer) {
                    _startHome();
                  } else {
                    _stopHome();
                  }
                }),
              DeviceRole.camera => CameraScreen(onChangeRole: changeRole),
              DeviceRole.viewer => ViewerShell(onChangeRole: changeRole),
            };
          },
        ),
      );
}

/// 보는 폰: 아래 탭으로 홈(실시간 보기·가족)·기록(시간대별 상태)·달성(메달)을 오간다.
/// IndexedStack이라 다른 탭에 가 있어도 홈의 연결은 끊기지 않는다.
class ViewerShell extends StatefulWidget {
  const ViewerShell({super.key, required this.onChangeRole});

  final VoidCallback onChangeRole;

  @override
  State<ViewerShell> createState() => _ViewerShellState();
}

class _ViewerShellState extends State<ViewerShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final home = HomeStore.instance;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          ViewerScreen(
            onOpenRecord: () => setState(() => _tab = 1),
            onOpenSettings: () => setState(() => _tab = 5),
          ),
          const RecordScreen(),
          const MemoriesScreen(),
          const SkinScreen(),
          const AchievementScreen(),
          SettingsScreen(onChangeRole: widget.onChangeRole),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: home,
        builder: (context, _) => TossBottomNavBar(
          selectedIndex: _tab,
          showSettingsBadge: home.ready && home.isOwner && home.requests.isNotEmpty,
          onSelected: (i) => setState(() => _tab = i),
        ),
      ),
    );
  }
}

/// 처음 실행 시: 이 기기를 카메라(공기계)로 쓸지, 뷰어(내 폰)로 쓸지 고른다.
class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key, required this.onSelect});

  final ValueChanged<DeviceRole> onSelect;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TossColors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: TossColors.amberSoft,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      alignment: Alignment.center,
                      child: const TossGraphic(TossGraphicKind.catMascot, size: 38),
                    ),
                    const SizedBox(width: 14),
                    const Text(
                      '냥캠',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: TossColors.ink900,
                        letterSpacing: -0.7,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  '이 기기를 어떻게 쓸까요?',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: TossColors.ink900,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '남는 공기계는 집에 두고, 지금 쓰는 폰으로 언제든 확인해요.',
                  style: TextStyle(fontSize: 14, color: TossColors.ink500),
                ),
                const SizedBox(height: 28),
                _roleCard(
                  graphic: TossGraphicKind.cameraDevice,
                  title: '카메라로 쓰기',
                  desc: '집에 두는 공기계로 반려동물을 촬영해요',
                  role: DeviceRole.camera,
                ),
                const SizedBox(height: 14),
                _roleCard(
                  graphic: TossGraphicKind.viewerPhone,
                  title: '보는 폰으로 쓰기',
                  desc: '밖에서 실시간 영상과 하루 기록을 봐요',
                  role: DeviceRole.viewer,
                ),
              ],
            ),
          ),
        ),
      );

  Widget _roleCard({
    required TossGraphicKind graphic,
    required String title,
    required String desc,
    required DeviceRole role,
  }) =>
      Material(
        color: TossColors.tileGray,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelect(role),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: TossColors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: TossGraphic(graphic, size: 36),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: TossColors.ink900,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(desc, style: const TextStyle(fontSize: 13.5, color: TossColors.ink500)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: TossColors.ink300, size: 24),
              ],
            ),
          ),
        ),
      );
}
