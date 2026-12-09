import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

/// 목업(cat_widget_mockup.html)의 CSS @keyframes를 그대로 옮긴, 실시간으로 움직이는 고양이 캠 장면.
/// 안드로이드 위젯·알림용 같은 그림은 네이티브 CatSceneRenderer.kt가 비트맵으로 그린다.
class AnimatedCatScene extends StatefulWidget {
  const AnimatedCatScene({super.key, this.confidence = 98, this.cameraLabel = '거실'});

  final int confidence;
  final String cameraLabel;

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
        painter: CatScenePainter(_elapsed, widget.confidence, widget.cameraLabel),
        child: const SizedBox.expand(),
      );
}

class CatScenePainter extends CustomPainter {
  CatScenePainter(this.elapsed, this.confidence, this.cameraLabel) : super(repaint: elapsed);

  final ValueListenable<int> elapsed;
  final int confidence;
  final String cameraLabel;

  static const w = 320.0;
  static const h = 160.0;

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
    // 320x160 장면을 가운데 맞춰 꽉 채운다 (넘치는 부분은 잘라냄).
    final s = math.max(size.width / w, size.height / h);
    c.save();
    c.clipRect(Offset.zero & size);
    c.translate((size.width - w * s) / 2, (size.height - h * s) / 2);
    c.scale(s);
    drawScene(c, elapsed.value, confidence, cameraLabel);
    c.restore();
  }

  @override
  bool shouldRepaint(CatScenePainter old) => old.confidence != confidence || old.cameraLabel != cameraLabel;

  static void drawScene(Canvas c, int ms, int confidence, String cameraLabel) {
    final p = Paint()..isAntiAlias = true;

    final tail = _pingPong(ms, 1600, -8, 14);
    final wand = _pingPong(ms, 2400, -10, 16);
    final pupilX = _pingPong(ms, 2400, -1.5, 1.5);
    final pupilY = _pingPong(ms, 2400, -1, -2);
    final ballX = _pingPong(ms, 5000, 262, 296);
    final ballSpin = _pingPong(ms, 5000, 0, 240);
    final paw = _keyframes(ms, 2400, const [0, 720, 1080, 1320, 1560, 1920, 2400], const [0, 0, -62, -48, -70, 0, 0]);
    final head = _keyframes(ms, 2400, const [0, 1080, 1560, 2400], const [0, -7, -7, 0]);
    final wiggle = _keyframes(ms, 2400, const [0, 720, 960, 1680, 2400], const [0, 0, -3, -3, 0]);

    // 방 배경 (깔끔한 토스 다크 슬레이트 톤)
    c.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF242D3B), Color(0xFF181F29)],
        ).createShader(const Rect.fromLTWH(0, 0, w, h)),
    );
    _fill(c, 'M230,0 L300,0 L260,110 L190,110 Z', const Color.fromARGB(15, 255, 255, 255));
    c.drawRect(const Rect.fromLTRB(0, 138, w, h), p..color = ink);
    c.drawOval(const Rect.fromLTRB(95, 140, 235, 152), p..color = const Color.fromARGB(64, 0, 0, 0));

    // 낚싯대 장난감
    c.save();
    _rotate(c, wand, 70, -6);
    c.drawLine(
      const Offset(70, -6),
      const Offset(70, 52),
      Paint()
        ..color = const Color.fromARGB(204, 255, 250, 243)
        ..strokeWidth = 1.2,
    );
    c.save();
    c.translate(70, 56);
    _oval(c, -5, 6, 4, 11, const Color(0xFFFF8FAB), 20);
    _oval(c, 5, 6, 4, 11, toy, -20);
    _oval(c, 0, 8, 3.5, 12, toy2);
    c.drawCircle(const Offset(0, -1), 4, p..color = toy2);
    c.restore();
    c.restore();

    // 털실 공
    c.save();
    c.translate(ballX, 146);
    c.rotate(_rad(ballSpin));
    c.drawCircle(const Offset(0, -9), 9, p..color = toy);
    _stroke(c, 'M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1', const Color(0xFF3D8FC9), 1.3);
    c.restore();

    // 꼬리
    c.save();
    _rotate(c, tail, 208, 128);
    _fill(c, 'M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z', fur);
    c.restore();

    // 몸통·엉덩이 (wiggle)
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

    // 머리 (고개 돌리기 + 눈동자)
    c.save();
    _rotate(c, head, 122, 100);
    _fill(c, 'M100,78 L104,52 L120,70 Z', fur);
    _fill(c, 'M104,72 L106,59 L114,68 Z', pink);
    _fill(c, 'M134,70 L148,52 L148,78 Z', fur);
    _fill(c, 'M138,68 L146,59 L145,72 Z', pink);
    c.drawOval(const Rect.fromLTRB(94, 65, 154, 115), p..color = fur);
    _stroke(c, 'M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10', furDark, 3);
    c.drawOval(const Rect.fromLTRB(111, 92, 137, 110), p..color = cream);
    p.color = ink;
    c.drawOval(const Rect.fromLTRB(106, 81, 118, 95), p);
    c.drawOval(const Rect.fromLTRB(130, 81, 142, 95), p);
    p.color = const Color(0xFFFFFFFF);
    c.drawCircle(Offset(110 + pupilX, 85 + pupilY), 2.2, p);
    c.drawCircle(Offset(134 + pupilX, 85 + pupilY), 2.2, p);
    _fill(c, 'M121,97 h6 l-3,3 z', const Color(0xFFFF7A90));
    _stroke(c, 'M124,100 q-3,5 -7,3 M124,100 q3,5 7,3', ink, 1.4);
    p.color = const Color.fromARGB(140, 255, 159, 178);
    c.drawOval(const Rect.fromLTRB(98, 95, 108, 101), p);
    c.drawOval(const Rect.fromLTRB(140, 95, 150, 101), p);
    _stroke(c, 'M96,96 h-12 M96,100 l-11,3 M152,96 h12 M152,100 l11,3', const Color.fromARGB(204, 255, 250, 243), 1);
    c.restore();

    // 스캔라인
    p.color = const Color.fromARGB(9, 255, 255, 255);
    for (var y = 0.0; y < h; y += 3) {
      c.drawRect(Rect.fromLTWH(0, y, w, 1), p);
    }

    // 토스 블루 감지 박스 + 라벨
    const box = Rect.fromLTRB(w * 0.31, h * 0.22, w * 0.75, h * 0.94);
    c.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = toy2,
    );
    final label = _text('고양이 $confidence%', 10, const Color(0xFFFFFFFF), bold: true);
    final lw = label.width + 10;
    c.drawRRect(
      RRect.fromLTRBR(box.left - 0.75, box.top - 15, box.left - 0.75 + lw, box.top, const Radius.circular(4)),
      Paint()..color = toy2,
    );
    label.paint(c, Offset(box.left + 4.25, box.top - 14));

    // OSD
    const osd = Color.fromARGB(191, 255, 255, 255);
    _text('CAM 01 · $cameraLabel', 9, osd).paint(c, const Offset(8, 6));
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final ts = _text('${now.year}.${two(now.month)}.${two(now.day)} ${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
        9, osd);
    ts.paint(c, Offset(w - 8 - ts.width, 6));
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

  /// CSS 50% 지점에서 꺾여 되돌아오는 ease-in-out 왕복 애니메이션.
  static double _pingPong(int ms, int period, double from, double to) {
    final half = period / 2;
    final cycle = ms % period;
    final frac = cycle < half ? cycle / half : (period - cycle) / half;
    return from + (to - from) * _smooth(frac);
  }

  /// CSS @keyframes 목록 보간.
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
}
