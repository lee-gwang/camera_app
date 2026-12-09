import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'home/home_store.dart';
import 'pairing/pair_info.dart';
import 'pairing/pairing_store.dart';
import 'rtc/rtc.dart';
import 'ui/achievement_screen.dart';
import 'ui/camera_screen.dart';
import 'ui/common.dart';
import 'ui/record_screen.dart';
import 'ui/viewer_screen.dart';
import 'usage/usage_log.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase가 안 되면 같은 와이파이(LAN) 연결만 쓴다.
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    debugPrint('Firebase init failed, LAN only: $e');
  }
  await Rtc.init();
  await PairingStore.instance.load();
  unawaited(UsageLog.ensureSignedIn());
  if (PairingStore.instance.role == DeviceRole.viewer) _startHome();
  runApp(const CatCamApp());
}

final _messengerKey = GlobalKey<ScaffoldMessengerState>();

final _lightTheme = () {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFFD9A57B),
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
  ).copyWith(
    // 진한 갈색 버튼 대신 연한 살구색.
    primary: const Color(0xFFC9946A),
    onPrimary: const Color(0xFFFFFFFF),
    primaryContainer: const Color(0xFFF6E2D2),
    onPrimaryContainer: const Color(0xFF5C3B24),
    secondary: const Color(0xFFA8957F),
    outline: const Color(0xFFC9BBAD),
    outlineVariant: const Color(0xFFE6DCD2),
    surface: const Color(0xFFFBF8F4),
    surfaceContainerLowest: const Color(0xFFFFFFFF),
    surfaceContainerLow: const Color(0xFFF7F2EC),
    surfaceContainer: const Color(0xFFF3EDE6),
    surfaceContainerHigh: const Color(0xFFEFE8E0),
    surfaceContainerHighest: const Color(0xFFEAE2D9),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xFFF6F1EB),
      indicatorColor: scheme.primaryContainer,
    ),
    cardTheme: const CardThemeData(color: Color(0xFFFFFFFF), elevation: 0),
  );
}();

bool _homeStarted = false;

/// 보는 폰: 집(가족) 연결 시작. 한 번만.
void _startHome() {
  if (_homeStarted) return;
  _homeStarted = true;
  HomeStore.instance.start().catchError((Object e) => debugPrint('HomeStore start failed: $e'));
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
    if (PairInfo.parse(link) == null && HomeStore.parseInvite(link) == null) return;
    store.setRole(DeviceRole.viewer);
    _startHome();
    // 초대 QR은 내 집이 준비된 뒤에 처리해야 한다 (로그인·집 읽기).
    for (var i = 0; i < 50 && HomeStore.instance.available && !HomeStore.instance.ready; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final err = await handleScannedLink(link);
    _messengerKey.currentState?.showSnackBar(SnackBar(content: Text(err ?? '연결했어요')));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '냥캠',
        scaffoldMessengerKey: _messengerKey,
        debugShowCheckedModeBanner: false,
        // 폰이 다크 모드여도 밝은 화면으로. 채도 낮은 따뜻한 색 (크림 배경 + 살구색 포인트).
        themeMode: ThemeMode.light,
        theme: _lightTheme,
        home: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            void changeRole() => store.setRole(DeviceRole.unset);
            return switch (store.role) {
              DeviceRole.unset => RoleSelectScreen(onSelect: (r) {
                  store.setRole(r);
                  if (r == DeviceRole.viewer) _startHome();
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
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            ViewerScreen(onChangeRole: widget.onChangeRole),
            const RecordScreen(),
            const AchievementScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.videocam_outlined), selectedIcon: Icon(Icons.videocam), label: '홈'),
            NavigationDestination(
                icon: Icon(Icons.edit_calendar_outlined), selectedIcon: Icon(Icons.edit_calendar), label: '기록'),
            NavigationDestination(
                icon: Icon(Icons.military_tech_outlined), selectedIcon: Icon(Icons.military_tech), label: '달성'),
          ],
        ),
      );
}

/// 처음 실행 시: 이 기기를 카메라(공기계)로 쓸지, 뷰어(내 폰)로 쓸지 고른다.
class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key, required this.onSelect});

  final ValueChanged<DeviceRole> onSelect;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '냥캠 🧀',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                const Text('이 기기를 어떻게 쓸까요?'),
                const SizedBox(height: 16),
                _roleCard(context, '📷 카메라로 쓰기', '집에 두는 공기계. 반려동물을 촬영해요.', DeviceRole.camera),
                const SizedBox(height: 16),
                _roleCard(context, '📱 보는 폰으로 쓰기', '밖에서 카메라 영상을 봐요.', DeviceRole.viewer),
              ],
            ),
          ),
        ),
      );

  Widget _roleCard(BuildContext context, String title, String desc, DeviceRole role) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelect(role),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(desc),
              ],
            ),
          ),
        ),
      );
}
