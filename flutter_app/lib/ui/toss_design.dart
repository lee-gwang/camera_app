import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';

/// 카카오톡 참고 화면(Toss / Flex 스타일)에서 추출한 깔끔한 화이트·쿨그레이·토스 블루 컬러 팔레트.
abstract final class TossColors {
  static const white = Color(0xFFFFFFFF);
  static const pageBg = Color(0xFFF5F6F8);
  static const tileGray = Color(0xFFF2F4F6);
  static const tileGrayPressed = Color(0xFFE5E8EB);

  static const blue = Color(0xFF3182F6);
  static const blueText = Color(0xFF1B64DA);
  static const blueSoft = Color(0xFFE8F3FF);
  static const blueTile = Color(0xFFEDF5FF);

  static const ink900 = Color(0xFF191F28);
  static const ink700 = Color(0xFF333D4B);
  static const ink600 = Color(0xFF4E5968);
  static const ink500 = Color(0xFF8B95A1);
  static const ink300 = Color(0xFFB0B8C1);

  static const divider = Color(0xFFF2F4F6);
  static const border = Color(0xFFE5E8EB);

  static const red = Color(0xFFF04452);
  static const redSoft = Color(0xFFFFECEE);
  static const green = Color(0xFF2EB875);
  static const greenSoft = Color(0xFFE8F9F0);
  static const amber = Color(0xFFFF9F2E);
  static const amberSoft = Color(0xFFFFF4E5);
  static const indigo = Color(0xFF6B7CFF);
}

ThemeData buildTossTheme() {
  const scheme = ColorScheme.light(
    primary: TossColors.blue,
    onPrimary: TossColors.white,
    primaryContainer: TossColors.blueSoft,
    onPrimaryContainer: TossColors.blueText,
    secondary: TossColors.ink600,
    onSecondary: TossColors.white,
    secondaryContainer: TossColors.tileGray,
    onSecondaryContainer: TossColors.ink700,
    surface: TossColors.white,
    onSurface: TossColors.ink900,
    onSurfaceVariant: TossColors.ink500,
    outline: TossColors.ink300,
    outlineVariant: TossColors.border,
    error: TossColors.red,
    onError: TossColors.white,
    surfaceContainerLowest: TossColors.white,
    surfaceContainerLow: Color(0xFFF9FAFB),
    surfaceContainer: TossColors.pageBg,
    surfaceContainerHigh: TossColors.tileGray,
    surfaceContainerHighest: TossColors.tileGray,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: TossColors.pageBg,
    dividerTheme: const DividerThemeData(color: TossColors.divider, thickness: 1, space: 1),
    appBarTheme: const AppBarTheme(
      backgroundColor: TossColors.white,
      foregroundColor: TossColors.ink900,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: TossColors.ink900,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: TossColors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: TossColors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: const TextStyle(
        color: TossColors.ink900,
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      contentTextStyle: const TextStyle(color: TossColors.ink600, fontSize: 15, height: 1.45),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: TossColors.white,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: TossColors.border,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: TossColors.ink900,
      contentTextStyle: const TextStyle(color: TossColors.white, fontSize: 14, fontWeight: FontWeight.w500),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    // 참고 PNG의 "일 시작하기" 버튼 스타일: 연한 블루(#E8F3FF) 배경 + 선명한 블루(#1B64DA) 글자
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: TossColors.blueSoft,
        foregroundColor: TossColors.blueText,
        disabledBackgroundColor: TossColors.tileGray,
        disabledForegroundColor: TossColors.ink300,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    // 참고 PNG의 "퇴근" 버튼 스타일: 테두리 없는 연회색(#F2F4F6) 배경 + 차콜(#333D4B) 글자
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: TossColors.tileGray,
        foregroundColor: TossColors.ink700,
        side: BorderSide.none,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: TossColors.ink600,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: -0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: TossColors.tileGray,
      selectedColor: TossColors.blueSoft,
      disabledColor: TossColors.tileGray,
      side: BorderSide.none,
      showCheckmark: false,
      labelStyle: const TextStyle(color: TossColors.ink700, fontWeight: FontWeight.w600, fontSize: 14),
      secondaryLabelStyle: const TextStyle(color: TossColors.blueText, fontWeight: FontWeight.w700, fontSize: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => TossColors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? TossColors.blue : TossColors.border,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: TossColors.tileGray,
      hintStyle: const TextStyle(color: TossColors.ink500),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: TossColors.blue, width: 1.6),
      ),
    ),
    textTheme: const TextTheme(
      headlineMedium: TextStyle(color: TossColors.ink900, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6),
      headlineSmall: TextStyle(color: TossColors.ink900, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5),
      titleLarge: TextStyle(color: TossColors.ink900, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.4),
      titleMedium: TextStyle(color: TossColors.ink900, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleSmall: TextStyle(color: TossColors.ink600, fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: -0.2),
      bodyLarge: TextStyle(color: TossColors.ink900, fontSize: 16, letterSpacing: -0.2),
      bodyMedium: TextStyle(color: TossColors.ink700, fontSize: 14, height: 1.45, letterSpacing: -0.2),
      bodySmall: TextStyle(color: TossColors.ink500, fontSize: 13, height: 1.4, letterSpacing: -0.1),
    ),
  );
}

/// 이모지를 모두 대체하는 Toss / Nano-Banana 3D 플랫 스타일 벡터 그래픽 종류.
enum TossGraphicKind {
  catMascot,
  cameraDevice,
  viewerPhone,
  liveStream,
  floatingPip,
  liveActivity,
  personAvatar,
  familyGroup,
  ownerCrown,
  kakaoTalk,
  qrCode,
  micTalk,
  micActive,
  watchingEye,
  speakerWave,
  statusWalk,
  statusHome,
  statusBath,
  statusHospital,
  statusPlay,
  statusSleep,
  widgetGrid,
  roleSwitch,
  previewSpark,
  pushBell,
}

/// 투명 배경 위에 부드러운 매트 그라데이션으로 그리는 Toss 스타일 벡터 아이콘 위젯.
class TossGraphic extends StatelessWidget {
  const TossGraphic(this.kind, {super.key, this.size = 32});

  final TossGraphicKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _TossGraphicPainter(kind)),
      );
}

class _TossGraphicPainter extends CustomPainter {
  const _TossGraphicPainter(this.kind);

  final TossGraphicKind kind;

  static final _cache = <String, Path>{};
  static Path _p(String d) => _cache.putIfAbsent(d, () => parseSvgPathData(d));

  @override
  void paint(Canvas c, Size size) {
    final s = math.min(size.width, size.height) / 48.0;
    c.save();
    c.translate((size.width - 48 * s) / 2, (size.height - 48 * s) / 2);
    c.scale(s);

    switch (kind) {
      case TossGraphicKind.catMascot:
        _drawCatMascot(c);
      case TossGraphicKind.cameraDevice:
        _drawCameraDevice(c);
      case TossGraphicKind.viewerPhone:
        _drawViewerPhone(c);
      case TossGraphicKind.liveStream:
        _drawLiveStream(c);
      case TossGraphicKind.floatingPip:
        _drawFloatingPip(c);
      case TossGraphicKind.liveActivity:
        _drawLiveActivity(c);
      case TossGraphicKind.personAvatar:
        _drawPersonAvatar(c);
      case TossGraphicKind.familyGroup:
        _drawFamilyGroup(c);
      case TossGraphicKind.ownerCrown:
        _drawOwnerCrown(c);
      case TossGraphicKind.kakaoTalk:
        _drawKakaoTalk(c);
      case TossGraphicKind.qrCode:
        _drawQrCode(c);
      case TossGraphicKind.micTalk:
        _drawMic(c, active: false);
      case TossGraphicKind.micActive:
        _drawMic(c, active: true);
      case TossGraphicKind.watchingEye:
        _drawWatchingEye(c);
      case TossGraphicKind.speakerWave:
        _drawSpeakerWave(c);
      case TossGraphicKind.statusWalk:
        _drawStatusWalk(c);
      case TossGraphicKind.statusHome:
        _drawStatusHome(c);
      case TossGraphicKind.statusBath:
        _drawStatusBath(c);
      case TossGraphicKind.statusHospital:
        _drawStatusHospital(c);
      case TossGraphicKind.statusPlay:
        _drawStatusPlay(c);
      case TossGraphicKind.statusSleep:
        _drawStatusSleep(c);
      case TossGraphicKind.widgetGrid:
        _drawWidgetGrid(c);
      case TossGraphicKind.roleSwitch:
        _drawRoleSwitch(c);
      case TossGraphicKind.previewSpark:
        _drawPreviewSpark(c);
      case TossGraphicKind.pushBell:
        _drawPushBell(c);
    }
    c.restore();
  }

  static Paint _grad(Offset a, Offset b, Color c1, Color c2) => Paint()
    ..isAntiAlias = true
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [c1, c2],
    ).createShader(Rect.fromPoints(a, b));

  static Paint _fill(Color color) => Paint()
    ..isAntiAlias = true
    ..color = color;

  static Paint _stroke(Color color, double width) => Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  static void _rrect(Canvas c, double x, double y, double w, double h, double r, Paint paint) =>
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), paint);

  /// 1) 치즈 태비 마스코트 (나노바나나 시안 1번)
  static void _drawCatMascot(Canvas c) {
    final fur = _grad(const Offset(10, 8), const Offset(38, 41), const Color(0xFFFFC46B), const Color(0xFFEC8B26));
    c.drawPath(
      _p('M9 19L10.6 9.6C10.9 7.8 13.1 7.1 14.4 8.3L20.5 14.2H27.5L33.6 8.3C34.9 7.1 37.1 7.8 37.4 9.6L39 19'
          'C40.3 21.8 41 24.8 41 27.6C41 35.4 33.6 40.5 24 40.5C14.4 40.5 7 35.4 7 27.6C7 24.8 7.7 21.8 9 19Z'),
      fur,
    );
    final earInner = _fill(const Color(0xFFFFE7C4));
    c.drawPath(_p('M12.2 17.8L13.3 11.4L18.4 16.3Z'), earInner);
    c.drawPath(_p('M35.8 17.8L34.7 11.4L29.6 16.3Z'), earInner);

    final stripe = _fill(const Color(0xFFDC7918));
    _rrect(c, 22.5, 14.2, 3.0, 6.4, 1.5, stripe);
    _rrect(c, 17.8, 15.0, 2.7, 5.0, 1.35, stripe);
    _rrect(c, 27.5, 15.0, 2.7, 5.0, 1.35, stripe);
    _rrect(c, 8.2, 26.5, 4.6, 2.3, 1.15, stripe);
    _rrect(c, 9.0, 30.3, 4.2, 2.3, 1.15, stripe);
    _rrect(c, 35.2, 26.5, 4.6, 2.3, 1.15, stripe);
    _rrect(c, 34.8, 30.3, 4.2, 2.3, 1.15, stripe);

    final eye = _fill(const Color(0xFF1F2733));
    c.drawCircle(const Offset(17.2, 25.5), 2.9, eye);
    c.drawCircle(const Offset(30.8, 25.5), 2.9, eye);
    final glint = _fill(Colors.white);
    c.drawCircle(const Offset(16.3, 24.5), 0.95, glint);
    c.drawCircle(const Offset(29.9, 24.5), 0.95, glint);

    final muzzle = _grad(const Offset(17, 27), const Offset(31, 35), const Color(0xFFFFF8EB), const Color(0xFFF3D4A3));
    c.drawCircle(const Offset(20.9, 31.2), 4.1, muzzle);
    c.drawCircle(const Offset(27.1, 31.2), 4.1, muzzle);
    c.drawOval(Rect.fromCenter(center: const Offset(24, 28.6), width: 4.8, height: 3.5), _fill(const Color(0xFF263040)));
  }

  /// 2) 홈 스마트 CCTV 카메라 (나노바나나 시안 2번)
  static void _drawCameraDevice(Canvas c) {
    c.drawOval(Rect.fromCenter(center: const Offset(24, 40.2), width: 22, height: 6.2), _fill(const Color(0xFFC5CFDD)));
    c.drawOval(Rect.fromCenter(center: const Offset(24, 38.9), width: 22, height: 5.4), _fill(const Color(0xFFE9EEF5)));
    _rrect(c, 21.2, 31.8, 5.6, 7.2, 2.2, _fill(const Color(0xFFB7C3D3)));
    _rrect(
      c,
      11.5,
      5.5,
      25,
      28.5,
      12.5,
      _grad(const Offset(12, 6), const Offset(36, 34), const Color(0xFFF5F8FC), const Color(0xFFCFD8E6)),
    );
    _rrect(c, 15.3, 9.3, 17.4, 20.8, 8.7, _fill(const Color(0xFF1F2937)));
    c.drawCircle(
      const Offset(24, 19.2),
      5.7,
      _grad(const Offset(18, 13), const Offset(30, 25), const Color(0xFF63AAFF), const Color(0xFF2563EB)),
    );
    c.drawCircle(const Offset(24, 19.2), 2.8, _fill(const Color(0xFF122444)));
    c.drawCircle(const Offset(22.2, 17.4), 1.15, _fill(const Color(0xFFC2E0FF)));
    c.drawCircle(const Offset(24, 26.8), 1.15, _fill(TossColors.green));
  }

  /// 3) 보는 폰 (스마트폰 + 블루 라이브 재생)
  static void _drawViewerPhone(Canvas c) {
    _rrect(
      c,
      11,
      5,
      26,
      38,
      6.5,
      _grad(const Offset(11, 5), const Offset(37, 43), const Color(0xFF3B4656), const Color(0xFF1F2733)),
    );
    _rrect(c, 14, 9, 20, 29.5, 3.8, _fill(const Color(0xFFEAF3FF)));
    _rrect(c, 20, 6.8, 8, 1.4, 0.7, _fill(const Color(0xFF6B7684)));
    c.drawCircle(
      const Offset(24, 23.5),
      6.4,
      _grad(const Offset(18, 17), const Offset(30, 30), const Color(0xFF5CA4FF), TossColors.blue),
    );
    c.drawPath(_p('M22.4 20.8L27.1 23.5L22.4 26.2Z'), _fill(Colors.white));
  }

  /// 4) 실시간 스트리밍 배지
  static void _drawLiveStream(Canvas c) {
    _rrect(
      c,
      5,
      11,
      27,
      26,
      7.5,
      _grad(const Offset(5, 11), const Offset(32, 37), const Color(0xFF5AA3FF), TossColors.blue),
    );
    c.drawPath(
      _p('M32 19.5L40.4 14.3C41.6 13.6 43 14.4 43 15.8V32.2C43 33.6 41.6 34.4 40.4 33.7L32 28.5Z'),
      _fill(const Color(0xFF8CC0FF)),
    );
    c.drawCircle(const Offset(13, 19), 2.8, _fill(Colors.white));
    _rrect(c, 18, 17.4, 8.5, 3.2, 1.6, _fill(const Color(0xFFC2DEFF)));
  }

  /// 5) 떠다니는 치즈 (PiP 미니 창)
  static void _drawFloatingPip(Canvas c) {
    _rrect(c, 5, 8, 38, 32, 8, _fill(const Color(0xFFE3E8EF)));
    c.drawPath(_p('M11 14H18.5M11 14V21.5M11 14L18.5 21.5'), _stroke(const Color(0xFF8B95A1), 2.6));
    _rrect(
      c,
      20.5,
      20,
      18.5,
      15.5,
      5,
      _grad(const Offset(20, 20), const Offset(39, 35), const Color(0xFF559EFF), TossColors.blue),
    );
    c.drawCircle(const Offset(29.8, 27.8), 3.8, _fill(const Color(0xFFFFB44C)));
  }

  /// 6) 잠금화면·다이나믹 아일랜드 라이브 액티비티
  static void _drawLiveActivity(Canvas c) {
    _rrect(c, 9, 5, 30, 38, 7.5, _fill(const Color(0xFFE4E9F1)));
    _rrect(c, 13.5, 11, 21, 8.5, 4.25, _fill(TossColors.ink900));
    c.drawCircle(const Offset(18.2, 15.25), 2.3, _fill(const Color(0xFFFFA93A)));
    c.drawCircle(const Offset(29.8, 15.25), 2.0, _fill(TossColors.green));
    _rrect(c, 14, 24, 20, 3.6, 1.8, _fill(const Color(0xFFC7D0DC)));
    _rrect(c, 14, 30.5, 13, 3.6, 1.8, _fill(const Color(0xFFC7D0DC)));
  }

  /// 7) 사용자 프로필 아바타
  static void _drawPersonAvatar(Canvas c) {
    c.drawCircle(const Offset(24, 24), 19, _fill(TossColors.blueSoft));
    c.drawCircle(const Offset(24, 18.5), 5.8, _fill(TossColors.blue));
    c.drawPath(
      _p('M13.8 35.2C15.7 30.5 19.5 27.8 24 27.8C28.5 27.8 32.3 30.5 34.2 35.2'),
      _stroke(TossColors.blue, 4.2),
    );
  }

  /// 8) 가족 구성원 아이콘
  static void _drawFamilyGroup(Canvas c) {
    c.drawCircle(const Offset(30.5, 17.5), 5.2, _fill(const Color(0xFFFFB24A)));
    _rrect(c, 23, 25, 15, 11, 5.5, _fill(const Color(0xFFFFCA7A)));
    c.drawCircle(const Offset(18.5, 16), 6.0, _fill(TossColors.blue));
    _rrect(c, 9.5, 24.2, 18, 13, 6.5, _fill(const Color(0xFF74B0FF)));
  }

  /// 9) 주인 왕관 배지
  static void _drawOwnerCrown(Canvas c) {
    c.drawCircle(const Offset(24, 24), 19, _fill(TossColors.amberSoft));
    c.drawPath(
      _p('M13 31.5L11.5 18.5L18.5 23.2L24 15.5L29.5 23.2L36.5 18.5L35 31.5Z'),
      _grad(const Offset(12, 15), const Offset(36, 32), const Color(0xFFFFC857), const Color(0xFFF0932B)),
    );
    _rrect(c, 13, 31, 22, 3.2, 1.6, _fill(const Color(0xFFE07D16)));
  }

  /// 10) 카카오톡 초대 아이콘
  static void _drawKakaoTalk(Canvas c) {
    _rrect(c, 5, 5, 38, 38, 11, _fill(const Color(0xFFFEE500)));
    c.drawPath(
      _p('M24 13.5C17.1 13.5 11.5 17.9 11.5 23.3C11.5 26.8 13.8 29.8 17.3 31.5L15.9 36.4'
          'C15.7 36.9 16.3 37.3 16.8 37L22.6 33.1C23.1 33.1 23.5 33.1 24 33.1C30.9 33.1 36.5 28.7 36.5 23.3'
          'C36.5 17.9 30.9 13.5 24 13.5Z'),
      _fill(TossColors.ink900),
    );
  }

  /// 11) QR 스캔 아이콘
  static void _drawQrCode(Canvas c) {
    _rrect(c, 5, 5, 38, 38, 11, _fill(TossColors.blueSoft));
    final s = _stroke(TossColors.blue, 2.8);
    _rrect(c, 12, 12, 9.5, 9.5, 2.4, s);
    _rrect(c, 26.5, 12, 9.5, 9.5, 2.4, s);
    _rrect(c, 12, 26.5, 9.5, 9.5, 2.4, s);
    _rrect(c, 26.5, 26.5, 4.2, 4.2, 1.1, _fill(TossColors.ink900));
    _rrect(c, 32, 32, 4.2, 4.2, 1.1, _fill(TossColors.blue));
    _rrect(c, 26.5, 32, 3.8, 3.8, 1.0, _fill(TossColors.blue));
    _rrect(c, 32, 26.5, 3.8, 3.8, 1.0, _fill(TossColors.ink900));
  }

  /// 12) 말하기 마이크
  static void _drawMic(Canvas c, {required bool active}) {
    final mainColor = active ? Colors.white : TossColors.blue;
    final subColor = active ? Colors.white.withValues(alpha: 0.78) : const Color(0xFF74B0FF);
    _rrect(c, 17.5, 7, 13, 21, 6.5, _fill(mainColor));
    c.drawPath(_p('M12.5 23C12.5 29.4 17.6 34.5 24 34.5C30.4 34.5 35.5 29.4 35.5 23'), _stroke(subColor, 3.4));
    c.drawPath(_p('M24 34.5V41M18 41H30'), _stroke(mainColor, 3.4));
  }

  /// 13) 카메라 오버레이: 보는 중 눈
  static void _drawWatchingEye(Canvas c) {
    c.drawPath(
      _p('M6 24C10.2 16.2 16.6 12.5 24 12.5C31.4 12.5 37.8 16.2 42 24C37.8 31.8 31.4 35.5 24 35.5'
          'C16.6 35.5 10.2 31.8 6 24Z'),
      _fill(Colors.white),
    );
    c.drawCircle(const Offset(24, 24), 6.2, _fill(TossColors.blue));
    c.drawCircle(const Offset(24, 24), 2.8, _fill(TossColors.ink900));
    c.drawCircle(const Offset(22.2, 22.2), 1.1, _fill(Colors.white));
  }

  /// 14) 카메라 오버레이: 말하는 중 스피커
  static void _drawSpeakerWave(Canvas c) {
    c.drawPath(_p('M9 19H15.5L24.5 11.5V36.5L15.5 29H9Z'), _fill(Colors.white));
    c.drawPath(_p('M30 18.2C32.4 20.8 32.4 27.2 30 29.8M35.2 13.8C39.6 18.8 39.6 29.2 35.2 34.2'), _stroke(Colors.white, 3.2));
  }

  /// 15) 산책 (나노바나나 시안 4번: 초록 잎사귀 + 치즈색·은회색 발자국)
  static void _drawStatusWalk(Canvas c) {
    c.drawPath(
      _p('M21.5 16.5C14.5 16.5 9.8 21.2 9.8 28.2C9.8 29.6 10.1 30.8 10.5 31.6'
          'C17.5 31.6 22.2 26.9 22.2 19.9C22.2 18.5 21.9 17.3 21.5 16.5Z'),
      _grad(const Offset(9, 16), const Offset(22, 32), const Color(0xFF4FD190), const Color(0xFF249F63)),
    );
    c.drawLine(const Offset(9, 34), const Offset(17.5, 23.5), _stroke(const Color(0xFF1D8551), 2.5));

    final amberPaw = _grad(const Offset(26, 12), const Offset(39, 25), const Color(0xFFFFC15E), const Color(0xFFEF9229));
    c.save();
    c.translate(32.5, 21.5);
    c.rotate(-0.2);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: 9.2, height: 7.2), amberPaw);
    c.restore();
    c.drawCircle(const Offset(26.8, 16.8), 2.0, amberPaw);
    c.drawCircle(const Offset(30.5, 14.2), 2.1, amberPaw);
    c.drawCircle(const Offset(35.1, 14.5), 2.1, amberPaw);
    c.drawCircle(const Offset(38.2, 17.8), 1.9, amberPaw);

    final silverPaw = _fill(const Color(0xFFC6D1E0));
    c.save();
    c.translate(27.2, 34.8);
    c.rotate(0.18);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: 7.6, height: 6.0), silverPaw);
    c.restore();
    c.drawCircle(const Offset(22.8, 30.5), 1.65, silverPaw);
    c.drawCircle(const Offset(26.1, 28.8), 1.75, silverPaw);
    c.drawCircle(const Offset(29.9, 29.4), 1.75, silverPaw);
    c.drawCircle(const Offset(32.2, 32.4), 1.55, silverPaw);
  }

  /// 16) 집 (나노바나나 시안 3번 & 참고 PNG '재택': 코랄 지붕 + 블루 창문 + 초록 나무)
  static void _drawStatusHome(Canvas c) {
    c.drawPath(
      _p('M10 21.5L22 11.5L36.5 21.5V37C36.5 38.4 35.4 39.5 34 39.5H12.5C11.1 39.5 10 38.4 10 37V21.5Z'),
      _fill(const Color(0xFFEEF2F7)),
    );
    c.drawPath(
      _p('M27.5 21.5H36.5V37C36.5 38.4 35.4 39.5 34 39.5H27.5V21.5Z'),
      _fill(const Color(0xFFD5DCE6)),
    );
    c.drawPath(
      _p('M7.2 22.2L20.3 10.4C21.3 9.5 22.8 9.5 23.8 10.4L39.8 22.2C40.7 22.9 40.2 24.4 39 24.4H29.5'
          'L22 16.5L10.8 24.4H8.2C7 24.4 6.4 22.9 7.2 22.2Z'),
      _grad(const Offset(7, 10), const Offset(40, 24), const Color(0xFFF66058), const Color(0xFFDF433B)),
    );
    _rrect(c, 16.5, 25.5, 6.5, 6.5, 1.8, _fill(TossColors.blue));
    c.drawPath(
      _p('M36 27.5L41.5 37.2C42 38.1 41.3 39.5 40.2 39.5H31.8C30.7 39.5 30 38.1 30.5 37.2L36 27.5Z'),
      _grad(const Offset(31, 27), const Offset(41, 40), const Color(0xFF45CC8A), const Color(0xFF21995F)),
    );
    c.drawPath(
      _p('M36 23L40.2 30.8C40.7 31.7 40 32.8 39 32.8H33C32 32.8 31.3 31.7 31.8 30.8L36 23Z'),
      _fill(const Color(0xFF4AD08E)),
    );
  }

  /// 17) 목욕 (나노바나나 시안 5번: 거품 가득한 스카이 블루 욕조)
  static void _drawStatusBath(Canvas c) {
    final foam = _grad(const Offset(14, 10), const Offset(34, 24), const Color(0xFFF2F8FF), const Color(0xFFBCE0FF));
    c.drawCircle(const Offset(27.5, 11.2), 2.6, foam);
    c.drawCircle(const Offset(33.2, 15.2), 1.8, foam);
    c.drawCircle(const Offset(19.5, 19.5), 5.6, foam);
    c.drawCircle(const Offset(26.8, 20.5), 4.5, foam);
    c.drawCircle(const Offset(14.2, 21.5), 3.6, foam);
    c.drawCircle(const Offset(32.2, 21.8), 3.2, foam);

    c.drawPath(
      _p('M9.5 25H38.5L36.4 33.8C35.5 37.2 32.5 39.5 29 39.5H19C15.5 39.5 12.5 37.2 11.6 33.8L9.5 25Z'),
      _grad(const Offset(10, 24), const Offset(38, 40), const Color(0xFF72B9FF), TossColors.blue),
    );
    _rrect(c, 7, 22.2, 34, 4.4, 2.2, _fill(const Color(0xFF5AA7FF)));
    _rrect(c, 14.5, 38.2, 3.6, 3.6, 1.8, _fill(const Color(0xFF2563EB)));
    _rrect(c, 29.9, 38.2, 3.6, 3.6, 1.8, _fill(const Color(0xFF2563EB)));
  }

  /// 18) 병원 (나노바나나 시안 6번: 화이트·쿨그레이 클리닉 건물 + 코랄 십자가)
  static void _drawStatusHospital(Canvas c) {
    _rrect(c, 7.5, 21, 9, 18.5, 2, _fill(const Color(0xFFDFE5EE)));
    _rrect(c, 31.5, 21, 9, 18.5, 2, _fill(const Color(0xFFCFD7E3)));
    _rrect(c, 6.5, 19, 10.5, 3.2, 1.6, _fill(const Color(0xFFC4CDD9)));
    _rrect(c, 31, 19, 10.5, 3.2, 1.6, _fill(const Color(0xFFB5C0CE)));
    _rrect(c, 14.5, 11.5, 19, 28, 2.5, _fill(const Color(0xFFF1F5FA)));
    _rrect(c, 13, 9.5, 22, 3.6, 1.8, _fill(const Color(0xFFC8D1DE)));

    final cross = _grad(const Offset(18, 16), const Offset(30, 27), const Color(0xFFF65E58), TossColors.red);
    _rrect(c, 22, 16, 4, 11, 1.4, cross);
    _rrect(c, 18.5, 19.5, 11, 4, 1.4, cross);
    c.drawPath(
      _p('M20.5 32.5C20.5 30.6 22.1 29 24 29C25.9 29 27.5 30.6 27.5 32.5V39.5H20.5V32.5Z'),
      _fill(const Color(0xFFB6C1CF)),
    );
  }

  /// 19) 놀기 (털실 공 + 금빛 방울)
  static void _drawStatusPlay(Canvas c) {
    c.drawCircle(
      const Offset(22, 26),
      12,
      _grad(const Offset(10, 14), const Offset(34, 38), const Color(0xFF68B0FF), TossColors.blue),
    );
    c.drawPath(
      _p('M13 21C18.5 26 25.5 26 31 21M11.5 27.5C18.5 32 26 32 32.5 27.5M19 14.8C23.5 22 23.5 29.5 19.5 37.2'),
      _stroke(const Color(0xFF1B64DA), 2.2),
    );
    c.drawCircle(
      const Offset(35.2, 13.8),
      5.2,
      _grad(const Offset(30, 9), const Offset(40, 19), const Color(0xFFFFCF66), const Color(0xFFF09819)),
    );
    c.drawCircle(const Offset(35.2, 14.2), 1.6, _fill(const Color(0xFF9C5B00)));
  }

  /// 20) 잠 / 자리 비움 (초승달 + 포근한 구름 + Z)
  static void _drawStatusSleep(Canvas c) {
    c.drawPath(
      _p('M29.5 9.5C23 10.6 18 16.3 18 23.2C18 30.8 24.2 37 31.8 37C34.1 37 36.2 36.4 38.1 35.4'
          'C35.7 37.5 32.4 38.8 28.8 38.8C20.5 38.8 13.8 32.1 13.8 23.8C13.8 16 19.7 9.6 27.4 8.8'
          'C28.1 8.7 28.9 9 29.5 9.5Z'),
      _grad(const Offset(14, 9), const Offset(38, 39), const Color(0xFFFFD066), const Color(0xFFF29E26)),
    );
    c.drawPath(
      _p('M11.5 35.5H28.5C31.7 35.5 34.2 33 34.2 29.9C34.2 27 32.1 24.7 29.3 24.4'
          'C28.4 20.7 25.1 18 21.1 18C16.5 18 12.8 21.6 12.6 26.2C9.9 26.7 7.8 29.1 7.8 31.8'
          'C7.8 33.9 9.5 35.5 11.5 35.5Z'),
      _grad(const Offset(8, 18), const Offset(34, 36), const Color(0xFFEDF2F8), const Color(0xFFCFD8E6)),
    );
    c.drawPath(_p('M31 10H37.2L31 16.2H37.2'), _stroke(TossColors.indigo, 2.4));
  }

  /// 21) 홈 화면 위젯 추가 아이콘
  static void _drawWidgetGrid(Canvas c) {
    _rrect(c, 7, 7, 15, 15, 4.5, _fill(TossColors.blue));
    _rrect(c, 26, 7, 15, 15, 4.5, _fill(const Color(0xFFDCE3EE)));
    _rrect(c, 7, 26, 15, 15, 4.5, _fill(const Color(0xFFDCE3EE)));
    _rrect(c, 26, 26, 15, 15, 4.5, _fill(TossColors.blueSoft));
    c.drawPath(_p('M33.5 30V37M30 33.5H37'), _stroke(TossColors.blue, 2.6));
  }

  /// 22) 기기 역할 전환 아이콘
  static void _drawRoleSwitch(Canvas c) {
    c.drawCircle(const Offset(24, 24), 19, _fill(const Color(0xFFEEF2F7)));
    c.drawPath(
      _p('M15 19H32M32 19L27.5 14.5M33 29H16M16 29L20.5 33.5'),
      _stroke(TossColors.ink700, 3.0),
    );
  }

  /// 23) 감지 미리보기 아이콘
  static void _drawPreviewSpark(Canvas c) {
    _rrect(c, 6, 9, 36, 30, 8, _fill(const Color(0xFFE7EDF5)));
    c.drawCircle(const Offset(20, 24), 6.5, _fill(const Color(0xFFFFA940)));
    c.drawCircle(const Offset(32, 19), 3.2, _fill(TossColors.blue));
    _rrect(c, 28, 26, 8, 3.2, 1.6, _fill(const Color(0xFFB8C4D4)));
  }

  /// 24) 행동 푸시 알림 벨 아이콘
  static void _drawPushBell(Canvas c) {
    c.drawCircle(const Offset(24, 37.5), 3.5, _fill(const Color(0xFFE07D16)));
    c.drawPath(
      _p('M24 9.5C17.4 9.5 12.5 14.4 12.5 21V28.5L9.5 33.2C9.1 33.9 9.6 34.8 10.4 34.8H37.6'
          'C38.4 34.8 38.9 33.9 38.5 33.2L35.5 28.5V21C35.5 14.4 30.6 9.5 24 9.5Z'),
      _grad(const Offset(12, 10), const Offset(36, 35), const Color(0xFFFFCA62), const Color(0xFFF0932B)),
    );
    c.drawCircle(const Offset(33.5, 13.5), 4.5, _fill(TossColors.red));
    c.drawCircle(const Offset(33.5, 13.5), 1.8, _fill(Colors.white));
  }

  @override
  bool shouldRepaint(_TossGraphicPainter oldDelegate) => oldDelegate.kind != kind;
}

/// 카카오톡 참고 화면 하단 탭바를 재현한 4탭(홈·기록·달성·설정) 둥근 화이트 탭바.
class TossBottomNavBar extends StatelessWidget {
  const TossBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.showSettingsBadge = false,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool showSettingsBadge;

  @override
  Widget build(BuildContext context) {
    const items = [
      (_NavGlyph.home, '홈'),
      (_NavGlyph.record, '기록'),
      (_NavGlyph.memories, '추억'),
      (_NavGlyph.skin, '스킨'),
      (_NavGlyph.medal, '달성'),
      (_NavGlyph.settings, '설정'),
    ];
    return Container(
      decoration: const BoxDecoration(
        color: TossColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: TossColors.border, width: 1)),
        boxShadow: [BoxShadow(color: Color(0x0A000000), blurRadius: 14, offset: Offset(0, -3))],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (final (i, item) in items.indexed)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => onSelected(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            SizedBox(
                              width: 26,
                              height: 26,
                              child: CustomPaint(painter: _NavIconPainter(item.$1, selected: selectedIndex == i)),
                            ),
                            if (item.$1 == _NavGlyph.settings && showSettingsBadge)
                              Positioned(
                                right: -2,
                                top: -1,
                                child: Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(color: TossColors.red, shape: BoxShape.circle),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.$2,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: selectedIndex == i ? FontWeight.w700 : FontWeight.w500,
                            color: selectedIndex == i ? TossColors.ink900 : TossColors.ink500,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _NavGlyph { home, record, memories, skin, medal, settings }

class _NavIconPainter extends CustomPainter {
  const _NavIconPainter(this.glyph, {required this.selected});

  final _NavGlyph glyph;
  final bool selected;

  @override
  void paint(Canvas c, Size size) {
    final s = size.width / 26.0;
    c.save();
    c.scale(s);
    final activeColor = TossColors.ink900;
    final idleStroke = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = TossColors.ink300;

    switch (glyph) {
      case _NavGlyph.home:
        final path = Path()
          ..moveTo(4.5, 11.5)
          ..lineTo(13, 4.2)
          ..lineTo(21.5, 11.5)
          ..lineTo(21.5, 21)
          ..quadraticBezierTo(21.5, 22.2, 20.3, 22.2)
          ..lineTo(15.5, 22.2)
          ..lineTo(15.5, 16.2)
          ..quadraticBezierTo(15.5, 15, 14.3, 15)
          ..lineTo(11.7, 15)
          ..quadraticBezierTo(10.5, 15, 10.5, 16.2)
          ..lineTo(10.5, 22.2)
          ..lineTo(5.7, 22.2)
          ..quadraticBezierTo(4.5, 22.2, 4.5, 21)
          ..close();
        if (selected) {
          c.drawPath(path, Paint()..color = activeColor);
        } else {
          c.drawPath(path, idleStroke);
        }
      case _NavGlyph.record:
        // 참고 PNG의 '근무' 탭 시계 아이콘 스타일 그대로
        if (selected) {
          c.drawCircle(const Offset(13, 13), 9.6, Paint()..color = activeColor);
          final hand = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = Colors.white;
          c.drawPath(
            Path()
              ..moveTo(13, 8.2)
              ..lineTo(13, 13.2)
              ..lineTo(9.8, 15.6),
            hand,
          );
        } else {
          c.drawCircle(const Offset(13, 13), 9.2, idleStroke);
          c.drawPath(
            Path()
              ..moveTo(13, 8.4)
              ..lineTo(13, 13.2)
              ..lineTo(16.2, 15.2),
            idleStroke,
          );
        }
      case _NavGlyph.memories:
        final frame = RRect.fromRectAndRadius(const Rect.fromLTWH(3.8, 5.5, 18.4, 15.0), const Radius.circular(4.0));
        final playTri = Path()
          ..moveTo(11.0, 10.0)
          ..lineTo(16.6, 13.0)
          ..lineTo(11.0, 16.0)
          ..close();
        if (selected) {
          c.drawRRect(frame, Paint()..color = activeColor);
          c.drawPath(playTri, Paint()..color = Colors.white);
        } else {
          c.drawRRect(frame, idleStroke);
          c.drawPath(playTri, Paint()..color = TossColors.ink300);
        }
      case _NavGlyph.skin:
        // 고양이 귀 실루엣 아이콘
        final cat = Path()
          ..moveTo(5.6, 11.2)
          ..lineTo(6.8, 5.2)
          ..lineTo(10.6, 8.2)
          ..lineTo(15.4, 8.2)
          ..lineTo(19.2, 5.2)
          ..lineTo(20.4, 11.2)
          ..cubicTo(20.6, 17.8, 17.2, 21.2, 13.0, 21.2)
          ..cubicTo(8.8, 21.2, 5.4, 17.8, 5.6, 11.2)
          ..close();
        if (selected) {
          c.drawPath(cat, Paint()..color = activeColor);
          c.drawCircle(const Offset(10.3, 13.5), 1.2, Paint()..color = Colors.white);
          c.drawCircle(const Offset(15.7, 13.5), 1.2, Paint()..color = Colors.white);
        } else {
          c.drawPath(cat, idleStroke);
          c.drawCircle(const Offset(10.3, 13.5), 1.0, Paint()..color = TossColors.ink300);
          c.drawCircle(const Offset(15.7, 13.5), 1.0, Paint()..color = TossColors.ink300);
        }
      case _NavGlyph.medal:
        if (selected) {
          c.drawCircle(const Offset(13, 10.8), 6.8, Paint()..color = activeColor);
          final ribbon = Path()
            ..moveTo(8.8, 16.6)
            ..lineTo(7.4, 22.5)
            ..lineTo(13, 19.8)
            ..lineTo(18.6, 22.5)
            ..lineTo(17.2, 16.6)
            ..close();
          c.drawPath(ribbon, Paint()..color = activeColor);
          c.drawCircle(const Offset(13, 10.8), 2.3, Paint()..color = Colors.white);
        } else {
          c.drawCircle(const Offset(13, 10.6), 6.5, idleStroke);
          c.drawPath(
            Path()
              ..moveTo(9.2, 16.2)
              ..lineTo(8.0, 22.0)
              ..lineTo(13, 19.5)
              ..lineTo(18.0, 22.0)
              ..lineTo(16.8, 16.2),
            idleStroke,
          );
        }
      case _NavGlyph.settings:
        if (selected) {
          c.drawCircle(const Offset(13, 13), 9.6, Paint()..color = activeColor);
          final line = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.9
            ..strokeCap = StrokeCap.round
            ..color = Colors.white;
          c.drawLine(const Offset(8.2, 10.2), const Offset(17.8, 10.2), line);
          c.drawLine(const Offset(8.2, 15.8), const Offset(17.8, 15.8), line);
          c.drawCircle(const Offset(11.0, 10.2), 2.0, Paint()..color = Colors.white);
          c.drawCircle(const Offset(15.0, 15.8), 2.0, Paint()..color = Colors.white);
        } else {
          c.drawLine(const Offset(5.2, 9.2), const Offset(20.8, 9.2), idleStroke);
          c.drawLine(const Offset(5.2, 16.8), const Offset(20.8, 16.8), idleStroke);
          c.drawCircle(const Offset(10.2, 9.2), 2.5, Paint()..color = TossColors.white);
          c.drawCircle(const Offset(10.2, 9.2), 2.5, idleStroke);
          c.drawCircle(const Offset(15.8, 16.8), 2.5, Paint()..color = TossColors.white);
          c.drawCircle(const Offset(15.8, 16.8), 2.5, idleStroke);
        }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_NavIconPainter oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.selected != selected;
}
