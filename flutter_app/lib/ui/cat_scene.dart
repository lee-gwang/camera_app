import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

/// 치즈 고양이의 네 가지 상태별 애니메이션 모드.
enum CatAnimMode {
  play('play', '놀고 있음', '놀이 중'),
  sleep('sleep', '자는 중', '꿀잠 중'),
  walk('walk', '산책 중', '산책 중'),
  hospital('hospital', '병원', '진료 중');

  const CatAnimMode(this.key, this.label, this.badgeLabel);
  final String key;
  final String label;
  final String badgeLabel;

  static CatAnimMode fromKey(String? raw) => switch (raw) {
        'walk' || '산책' || '산책 중' => CatAnimMode.walk,
        'hospital' || '병원' || '병원에 있어요' => CatAnimMode.hospital,
        'sleep' || '잠' || '자는 중' || '자리 비움' => CatAnimMode.sleep,
        _ => CatAnimMode.play,
      };
}

/// 실시간으로 움직이는 치즈 고양이 애니메이션 위젯.
/// [characterOnly]가 true면 안드로이드 '떠다니는 치즈'처럼 배경·테두리 없이 치즈와 소품만 그린다.
class AnimatedCatScene extends StatefulWidget {
  const AnimatedCatScene({
    super.key,
    this.confidence = 98,
    this.cameraLabel = '거실',
    this.mode = CatAnimMode.play,
    this.characterOnly = false,
  });

  final int confidence;
  final String cameraLabel;
  final CatAnimMode mode;
  final bool characterOnly;

  @override
  State<AnimatedCatScene> createState() => _AnimatedCatSceneState();
}

class _AnimatedCatSceneState extends State<AnimatedCatScene> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _elapsed = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _elapsed.value = d.inMilliseconds)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: CatScenePainter(
          _elapsed,
          widget.confidence,
          widget.cameraLabel,
          mode: widget.mode,
          characterOnly: widget.characterOnly,
        ),
        child: const SizedBox.expand(),
      );
}

class CatScenePainter extends CustomPainter {
  CatScenePainter(
    this.elapsed,
    this.confidence,
    this.cameraLabel, {
    this.mode = CatAnimMode.play,
    this.characterOnly = false,
  }) : super(repaint: elapsed);

  final ValueListenable<int> elapsed;
  final int confidence;
  final String cameraLabel;
  final CatAnimMode mode;
  final bool characterOnly;

  static const w = 320.0;
  static const h = 160.0;
  static const overlayW = 216.0;
  static const overlayH = 136.0;

  static const fur = Color(0xFFFFA940);
  static const furDark = Color(0xFFDF7E1B);
  static const cream = Color(0xFFFFF5E6);
  static const pink = Color(0xFFFF95A8);
  static const ink = Color(0xFF151B24);
  static const toy = Color(0xFF59A5FF);
  static const toy2 = Color(0xFF3182F6);

  static final _paths = <String, Path>{};
  static Path _path(String d) => _paths.putIfAbsent(d, () => parseSvgPathData(d));

  @override
  void paint(Canvas c, Size size) {
    if (characterOnly) {
      final s = math.min(size.width / overlayW, size.height / overlayH);
      c.save();
      c.translate((size.width - overlayW * s) / 2, (size.height - overlayH * s) / 2);
      c.scale(s);
      c.translate(-48, -20);
      _drawModeActor(c, elapsed.value, mode, overlayOnly: true);
      c.restore();
      return;
    }

    final s = math.max(size.width / w, size.height / h);
    c.save();
    c.clipRect(Offset.zero & size);
    c.translate((size.width - w * s) / 2, (size.height - h * s) / 2);
    c.scale(s);
    drawScene(c, elapsed.value, confidence, cameraLabel, mode: mode);
    c.restore();
  }

  @override
  bool shouldRepaint(CatScenePainter old) =>
      old.confidence != confidence ||
      old.cameraLabel != cameraLabel ||
      old.mode != mode ||
      old.characterOnly != characterOnly;

  static void drawScene(
    Canvas c,
    int ms,
    int confidence,
    String cameraLabel, {
    CatAnimMode mode = CatAnimMode.play,
  }) {
    final p = Paint()..isAntiAlias = true;

    final colors = switch (mode) {
      CatAnimMode.play => const [Color(0xFF242D3B), Color(0xFF181F29)],
      CatAnimMode.sleep => const [Color(0xFF1B2234), Color(0xFF121724)],
      CatAnimMode.walk => const [Color(0xFF1E332B), Color(0xFF15241E)],
      CatAnimMode.hospital => const [Color(0xFF232D3B), Color(0xFF19212C)],
    };
    c.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(const Rect.fromLTWH(0, 0, w, h)),
    );
    _fill(c, 'M230,0 L300,0 L260,110 L190,110 Z', const Color.fromARGB(14, 255, 255, 255));
    c.drawRect(const Rect.fromLTRB(0, 138, w, h), p..color = ink);

    _drawModeActor(c, ms, mode, overlayOnly: false);

    // 은은한 스캔라인
    p.color = const Color.fromARGB(8, 255, 255, 255);
    for (var y = 0.0; y < h; y += 3) {
      c.drawRect(Rect.fromLTWH(0, y, w, 1), p);
    }

    // 상태별 컬러 감지 테두리 + 라벨
    const box = Rect.fromLTRB(56, 34, 246, 151);
    final accent = switch (mode) {
      CatAnimMode.play => toy2,
      CatAnimMode.sleep => const Color(0xFF6B7CFF),
      CatAnimMode.walk => const Color(0xFF2EB875),
      CatAnimMode.hospital => const Color(0xFFF04452),
    };
    c.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = accent,
    );
    final label = _text('${mode.badgeLabel} · 고양이 $confidence%', 10, const Color(0xFFFFFFFF), bold: true);
    final lw = label.width + 10;
    c.drawRRect(
      RRect.fromLTRBR(box.left - 0.75, box.top - 15, box.left - 0.75 + lw, box.top, const Radius.circular(4)),
      Paint()..color = accent,
    );
    label.paint(c, Offset(box.left + 4.25, box.top - 14));

    const osd = Color.fromARGB(191, 255, 255, 255);
    _text('냥캠 · $cameraLabel', 9, osd).paint(c, const Offset(8, 6));
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final ts = _text(
      '${now.year}.${two(now.month)}.${two(now.day)} ${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
      9,
      osd,
    );
    ts.paint(c, Offset(w - 8 - ts.width, 6));
  }

  static void _drawModeActor(Canvas c, int ms, CatAnimMode mode, {required bool overlayOnly}) {
    switch (mode) {
      case CatAnimMode.play:
        _drawPlayCat(c, ms, overlayOnly: overlayOnly);
      case CatAnimMode.sleep:
        _drawSleepCat(c, ms);
      case CatAnimMode.walk:
        _drawWalkCat(c, ms, overlayOnly: overlayOnly);
      case CatAnimMode.hospital:
        _drawHospitalCat(c, ms, overlayOnly: overlayOnly);
    }
  }

  // ---------------- 1. 놀고 있는 치즈 (앞발 쪽 공 + 깃털 낚싯대) ----------------

  static void _drawPlayCat(Canvas c, int ms, {required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final tail = _pingPong(ms, 1600, -8, 14);
    final wand = _pingPong(ms, 2400, -9, 13);
    final pupilX = _pingPong(ms, 2400, -1.8, 1.2);
    final pupilY = _pingPong(ms, 2400, -1, -2);
    // 앞발 바로 앞(왼쪽)에서 공이 통통 굴러다닌다
    final ballX = _pingPong(ms, 2400, 72, 98);
    final ballSpin = _pingPong(ms, 2400, -210, 0);
    final paw = _keyframes(ms, 2400, const [0, 720, 1080, 1320, 1560, 1920, 2400], const [0, 0, -62, -48, -70, 0, 0]);
    final head = _keyframes(ms, 2400, const [0, 1080, 1560, 2400], const [0, -7, -7, 0]);
    final wiggle = _keyframes(ms, 2400, const [0, 720, 960, 1680, 2400], const [0, 0, -3, -3, 0]);

    p.color = overlayOnly ? const Color.fromARGB(42, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(108, 140, 228, 151), p);
    c.drawOval(Rect.fromLTRB(ballX - 9, 143, ballX + 9, 149), p);

    // 낚싯대 장난감
    c.save();
    if (overlayOnly) {
      _rotate(c, wand, 62, 30);
      _stroke(c, 'M56,28 L68,38', const Color(0xFF8B95A1), 3.2);
      c.drawCircle(const Offset(56, 28), 2.8, p..color = toy2);
      c.drawLine(
        const Offset(68, 38),
        const Offset(72, 58),
        Paint()
          ..color = const Color.fromARGB(210, 180, 190, 205)
          ..strokeWidth = 1.3,
      );
      c.translate(72, 62);
    } else {
      _rotate(c, wand, 70, -6);
      c.drawLine(
        const Offset(70, -6),
        const Offset(70, 52),
        Paint()
          ..color = const Color.fromARGB(204, 255, 250, 243)
          ..strokeWidth = 1.2,
      );
      c.translate(70, 56);
    }
    _oval(c, -5, 6, 4, 10.5, const Color(0xFFFF7E95), 20);
    _oval(c, 5, 6, 4, 10.5, toy, -20);
    _oval(c, 0, 7.5, 3.5, 11.5, const Color(0xFFFFC247));
    c.drawCircle(const Offset(0, -1), 3.8, p..color = const Color(0xFFFFC247));
    c.restore();

    // 꼬리
    c.save();
    _rotate(c, tail, 208, 128);
    _fill(c, 'M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z', fur);
    c.restore();

    // 몸통·엉덩이
    c.save();
    c.translate(0, wiggle);
    c.drawOval(const Rect.fromLTRB(128, 94, 216, 146), p..color = fur);
    _stroke(c, 'M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0', furDark, 3);
    c.drawOval(const Rect.fromLTRB(182, 134, 210, 146), p..color = fur);
    c.drawOval(const Rect.fromLTRB(137, 134, 159, 146), p..color = cream);
    c.restore();

    // 앞발 휘두르기
    c.save();
    _rotate(c, paw, 128, 112);
    c.drawRRect(RRect.fromLTRBR(120, 108, 135, 142, const Radius.circular(7.5)), p..color = fur);
    c.drawOval(const Rect.fromLTRB(118.5, 134, 136.5, 146), p..color = cream);
    c.restore();

    // 머리
    _drawCatHead(
      c,
      pivotX: 122,
      pivotY: 100,
      rot: head,
      pupilX: pupilX,
      pupilY: pupilY,
      closedEyes: false,
      whiskerColor: overlayOnly ? const Color.fromARGB(220, 120, 130, 145) : const Color.fromARGB(204, 255, 250, 243),
    );

    // 앞발 바로 앞 털실 공
    c.save();
    c.translate(ballX, 145);
    c.rotate(_rad(ballSpin));
    c.drawCircle(const Offset(0, -9), 9, p..color = toy);
    _stroke(c, 'M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1', const Color(0xFF2563EB), 1.4);
    c.restore();
  }

  // ---------------- 2. 자는 치즈 (방석 + 숨쉬기 + 코풍선 + Zzz) ----------------

  static void _drawSleepCat(Canvas c, int ms) {
    final p = Paint()..isAntiAlias = true;
    final breath = _pingPong(ms, 3200, 0, 1);
    final tail = _pingPong(ms, 3800, -24, -15);
    final zFloat = (ms % 2800) / 2800.0;

    c.drawOval(const Rect.fromLTRB(80, 137, 244, 152), p..color = const Color.fromARGB(45, 20, 26, 36));
    c.drawOval(const Rect.fromLTRB(84, 128, 240, 150), p..color = const Color(0xFFCFD9E6));
    c.drawOval(const Rect.fromLTRB(91, 126, 233, 145), p..color = const Color(0xFFEBF1F8));

    c.save();
    _rotate(c, tail, 206, 132);
    _fill(c, 'M204,132 C232,130 240,108 228,94 C224,89 218,93 221,98 C227,108 221,121 202,124 Z', fur);
    c.restore();

    c.drawOval(Rect.fromLTRB(124, 98 - breath * 2.8, 218, 143), p..color = fur);
    _stroke(
      c,
      'M150,${107 - breath * 2} q8,-5 16,0 M170,${104 - breath * 2.4} q8,-5 16,0 M190,${108 - breath * 2} q6,-4 12,0',
      furDark,
      3,
    );

    c.drawOval(const Rect.fromLTRB(108, 131, 130, 142), p..color = cream);
    c.drawOval(const Rect.fromLTRB(132, 132, 152, 142), p..color = cream);

    c.save();
    c.translate(4, 10 - breath * 1.0);
    _drawCatHead(
      c,
      pivotX: 122,
      pivotY: 100,
      rot: -7,
      pupilX: 0,
      pupilY: 0,
      closedEyes: true,
      whiskerColor: const Color.fromARGB(200, 140, 150, 165),
    );
    final bubbleR = 2.4 + breath * 3.6;
    final bx = 104.0 - breath * 2.0;
    final by = 99.0 - breath * 1.5;
    c.drawCircle(Offset(bx, by), bubbleR, p..color = const Color.fromARGB(135, 210, 234, 255));
    c.drawCircle(
      Offset(bx, by),
      bubbleR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color.fromARGB(210, 255, 255, 255),
    );
    c.drawCircle(Offset(bx - bubbleR * 0.32, by - bubbleR * 0.32), 1.1, p..color = const Color(0xFFFFFFFF));
    c.restore();

    final z1Y = 58 - zFloat * 14;
    final z1Alpha = ((1 - (zFloat * 2 - 1).abs()) * 230).round().clamp(40, 230);
    _stroke(c, 'M158,$z1Y h9 l-9,9 h9', Color.fromARGB(z1Alpha, 107, 124, 255), 2.3);
    final z2Phase = ((ms + 1400) % 2800) / 2800.0;
    final z2Y = 46 - z2Phase * 12;
    final z2Alpha = ((1 - (z2Phase * 2 - 1).abs()) * 210).round().clamp(30, 210);
    _stroke(c, 'M174,$z2Y h6.5 l-6.5,6.5 h6.5', Color.fromARGB(z2Alpha, 120, 165, 255), 1.9);
  }

  // ---------------- 3. 산책 중인 치즈 (초록 하네스 + 총총걸음 + 나비·나뭇잎) ----------------

  static void _drawWalkCat(Canvas c, int ms, {required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final phase = ((ms % 860) / 860.0) * 2 * math.pi;
    final swing = math.sin(phase) * 21.0;
    final bob = -math.sin(phase).abs() * 4.0;
    final tail = _pingPong(ms, 860, 6, 18);

    p.color = overlayOnly ? const Color.fromARGB(40, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(110, 142, 222, 150), p);

    final leaf1X = 92.0 + ((ms ~/ 18) % 145);
    final leaf2X = 92.0 + (((ms + 1300) ~/ 18) % 145);
    _ovalAt(c, leaf1X, 145, 4.5, 2.2, const Color(0xFF2EB875), -15);
    _ovalAt(c, leaf2X, 147, 3.8, 1.9, const Color(0xFF5CD699), 12);

    _drawWalkLeg(c, x: 140, y: 122 + bob, angle: swing, dark: true);
    _drawWalkLeg(c, x: 186, y: 122 + bob, angle: -swing, dark: true);

    c.save();
    c.translate(0, bob);
    _rotate(c, tail, 204, 112);
    _fill(c, 'M202,114 C224,104 236,74 226,55 C222,49 215,53 218,60 C224,74 216,96 200,104 Z', fur);
    c.restore();

    c.save();
    c.translate(0, bob);
    c.drawOval(const Rect.fromLTRB(126, 92, 212, 136), p..color = fur);
    _stroke(c, 'M150,100 q8,-5 16,0 M170,97 q8,-5 16,0 M190,101 q6,-4 12,0', furDark, 3);
    _stroke(c, 'M134,98 C132,114 136,126 146,132 M148,94 C150,112 148,124 144,132', const Color(0xFF2EB875), 3.6);
    c.drawCircle(const Offset(131, 118), 3.6, p..color = const Color(0xFFFFC233));
    c.drawCircle(const Offset(131, 118.5), 1.1, p..color = const Color(0xFFB87400));
    c.restore();

    _drawWalkLeg(c, x: 128, y: 122 + bob, angle: -swing, dark: false);
    _drawWalkLeg(c, x: 196, y: 122 + bob, angle: swing, dark: false);

    c.save();
    c.translate(0, bob * 0.85);
    _drawCatHead(
      c,
      pivotX: 122,
      pivotY: 98,
      rot: 3,
      pupilX: -1.6,
      pupilY: -1.2,
      closedEyes: false,
      whiskerColor: overlayOnly ? const Color.fromARGB(220, 120, 130, 145) : const Color.fromARGB(204, 255, 250, 243),
    );
    c.restore();

    final bx = 68 + math.sin(ms / 360.0) * 5.0;
    final by = 62 + math.cos(ms / 280.0) * 6.0;
    final flap = 0.42 + _pingPong(ms, 240, 0, 0.58);
    c.save();
    c.translate(bx, by);
    c.scale(flap, 1);
    c.drawOval(const Rect.fromLTRB(-8, -7, 0, 2), p..color = const Color(0xFFFFC83D));
    c.drawOval(const Rect.fromLTRB(0, -7, 8, 2), p);
    c.drawOval(const Rect.fromLTRB(-6, 0, 0, 6.5), p..color = const Color(0xFFFF7E95));
    c.drawOval(const Rect.fromLTRB(0, 0, 6, 6.5), p);
    c.restore();
  }

  static void _drawWalkLeg(Canvas c, {required double x, required double y, required double angle, required bool dark}) {
    final p = Paint()..isAntiAlias = true;
    c.save();
    _rotate(c, angle, x + 5.5, y);
    c.drawRRect(RRect.fromLTRBR(x, y, x + 11, y + 23, const Radius.circular(5.5)), p..color = dark ? furDark : fur);
    c.drawOval(Rect.fromLTRB(x - 1, y + 18, x + 12, y + 25), p..color = cream);
    c.restore();
  }

  // ---------------- 4. 병원 간 치즈 (넥카라 + 반창고 + 구급상자 + 하트) ----------------

  static void _drawHospitalCat(Canvas c, int ms, {required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final tail = _pingPong(ms, 2600, -12, 2);
    final head = _pingPong(ms, 3000, -2.5, 3.5);
    final pupilX = _pingPong(ms, 3000, -1.8, 1.5);
    final blinkCycle = ms % 2800;
    final blink = blinkCycle >= 2620 && blinkCycle <= 2780;
    final heartPulse = _pingPong(ms, 1200, 0.9, 1.14);
    final heartBob = _pingPong(ms, 1800, -3, 3);

    p.color = overlayOnly ? const Color.fromARGB(42, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(118, 141, 218, 150), p);
    c.drawOval(const Rect.fromLTRB(58, 142, 92, 149), p);

    // 구급상자
    c.drawRRect(RRect.fromLTRBR(69, 112, 81, 120, const Radius.circular(3)), p..color = const Color(0xFFD0D8E4));
    c.drawRRect(RRect.fromLTRBR(59, 117, 91, 144, const Radius.circular(6)), p..color = const Color(0xFFF2F5FA));
    c.drawRRect(RRect.fromLTRBR(59, 136, 91, 144, const Radius.circular(5)), p..color = const Color(0xFFDCE3EE));
    c.drawRRect(RRect.fromLTRBR(73, 123.5, 77, 136.5, const Radius.circular(1.5)), p..color = const Color(0xFFF04452));
    c.drawRRect(RRect.fromLTRBR(68.5, 128, 81.5, 132, const Radius.circular(1.5)), p..color = const Color(0xFFF04452));

    c.save();
    _rotate(c, tail, 198, 134);
    _fill(c, 'M196,134 C222,132 228,112 218,98 C214,93 208,97 211,102 C217,112 211,124 194,126 Z', fur);
    c.restore();

    c.drawOval(const Rect.fromLTRB(126, 98, 202, 146), p..color = fur);
    c.drawOval(const Rect.fromLTRB(140, 108, 174, 142), p..color = cream);
    c.drawOval(const Rect.fromLTRB(124, 135, 143, 146), p..color = cream);
    c.drawOval(const Rect.fromLTRB(146, 135, 165, 146), p..color = cream);

    // 넥카라 뒤쪽 반투명 원뿔
    c.save();
    _rotate(c, head, 126, 98);
    c.drawOval(const Rect.fromLTRB(82, 54, 170, 122), p..color = const Color.fromARGB(115, 196, 224, 255));
    c.drawOval(
      const Rect.fromLTRB(82, 54, 170, 122),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color.fromARGB(190, 106, 174, 255),
    );
    c.restore();

    _drawCatHead(
      c,
      pivotX: 126,
      pivotY: 98,
      rot: head,
      pupilX: pupilX,
      pupilY: -0.8,
      closedEyes: blink,
      whiskerColor: const Color.fromARGB(200, 135, 148, 165),
      hasBandage: true,
    );

    // 넥카라 앞쪽 턱 감싸는 반투명 테
    c.save();
    _rotate(c, head, 126, 98);
    _fill(
      c,
      'M90,98 C100,122 150,122 160,98 L149,104 C139,116 111,116 101,104 Z',
      const Color.fromARGB(165, 225, 240, 255),
    );
    _stroke(c, 'M90,98 C100,122 150,122 160,98', const Color.fromARGB(210, 96, 168, 255), 1.6);
    c.restore();

    // 회복 하트
    c.save();
    c.translate(172, 52 + heartBob);
    c.scale(heartPulse);
    _fill(
      c,
      'M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z',
      const Color(0xFFF04452),
    );
    c.restore();
  }

  // ---------------- 공통 고양이 얼굴 ----------------

  static void _drawCatHead(
    Canvas c, {
    required double pivotX,
    required double pivotY,
    required double rot,
    required double pupilX,
    required double pupilY,
    required bool closedEyes,
    required Color whiskerColor,
    bool hasBandage = false,
  }) {
    final p = Paint()..isAntiAlias = true;
    c.save();
    _rotate(c, rot, pivotX, pivotY);
    _fill(c, 'M100,78 L104,52 L120,70 Z', fur);
    _fill(c, 'M104,72 L106,59 L114,68 Z', pink);
    _fill(c, 'M134,70 L148,52 L148,78 Z', fur);
    _fill(c, 'M138,68 L146,59 L145,72 Z', pink);
    c.drawOval(const Rect.fromLTRB(94, 65, 154, 115), p..color = fur);
    _stroke(c, 'M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10', furDark, 3);

    if (hasBandage) {
      c.save();
      _rotate(c, 14, 139, 73);
      c.drawRRect(RRect.fromLTRBR(132, 70, 146, 76, const Radius.circular(3)), p..color = const Color(0xFFFFFAF5));
      c.drawCircle(const Offset(139, 73), 1.4, p..color = const Color(0xFFF04452));
      c.restore();
    }

    c.drawOval(const Rect.fromLTRB(111, 92, 137, 110), p..color = cream);

    if (closedEyes) {
      _stroke(c, 'M106,88 q6,5 12,0 M130,88 q6,5 12,0', ink, 2.2);
    } else {
      p.color = ink;
      c.drawOval(const Rect.fromLTRB(106, 81, 118, 95), p);
      c.drawOval(const Rect.fromLTRB(130, 81, 142, 95), p);
      p.color = const Color(0xFFFFFFFF);
      c.drawCircle(Offset(110 + pupilX, 85 + pupilY), 2.2, p);
      c.drawCircle(Offset(134 + pupilX, 85 + pupilY), 2.2, p);
    }

    _fill(c, 'M121,97 h6 l-3,3 z', const Color(0xFFFF7A90));
    _stroke(c, 'M124,100 q-3,5 -7,3 M124,100 q3,5 7,3', ink, 1.4);
    p.color = const Color.fromARGB(140, 255, 159, 178);
    c.drawOval(const Rect.fromLTRB(98, 95, 108, 101), p);
    c.drawOval(const Rect.fromLTRB(140, 95, 150, 101), p);
    _stroke(c, 'M96,96 h-11 M96,100 l-10,3 M152,96 h11 M152,100 l10,3', whiskerColor, 1.1);
    c.restore();
  }

  static TextPainter _text(String s, double size, Color color, {bool bold = false}) => TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(fontSize: size, color: color, fontWeight: bold ? FontWeight.bold : FontWeight.normal),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  static double _rad(double deg) => deg * math.pi / 180;

  static void _rotate(Canvas c, double deg, double px, double py) {
    c.translate(px, py);
    c.rotate(_rad(deg));
    c.translate(-px, -py);
  }

  static double _pingPong(int ms, int period, double from, double to) {
    final half = period / 2;
    final cycle = ms % period;
    final frac = cycle < half ? cycle / half : (period - cycle) / half;
    return from + (to - from) * _smooth(frac);
  }

  static double _keyframes(int ms, int period, List<int> times, List<double> values) {
    final t = ms % period;
    for (var i = 0; i < times.length - 1; i++) {
      final t0 = times[i], t1 = times[i + 1];
      if (t >= t0 && t <= t1) {
        final frac = t1 == t0 ? 0.0 : (t - t0) / (t1 - t0);
        return values[i] + (values[i + 1] - values[i]) * _smooth(frac);
      }
    }
    return values.last;
  }

  static double _smooth(double x) {
    final c = x.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  static void _fill(Canvas c, String d, Color color) => c.drawPath(_path(d), Paint()..color = color);

  static void _stroke(Canvas c, String d, Color color, double width) => c.drawPath(
        _path(d),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );

  static void _oval(Canvas c, double cx, double cy, double rx, double ry, Color color, [double rot = 0]) {
    c.save();
    c.rotate(_rad(rot));
    c.drawOval(Rect.fromLTRB(cx - rx, cy - ry, cx + rx, cy + ry), Paint()..color = color);
    c.restore();
  }

  static void _ovalAt(Canvas c, double cx, double cy, double rx, double ry, Color color, [double rot = 0]) {
    c.save();
    c.translate(cx, cy);
    c.rotate(_rad(rot));
    c.drawOval(Rect.fromLTRB(-rx, -ry, rx, ry), Paint()..color = color);
    c.restore();
  }
}
