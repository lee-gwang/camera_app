import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../pairing/pairing_store.dart';
import 'cat_breeds.dart';

class _NanoCatParts {
  static const bodyNames = {
    'head',
    'head_sleep',
    'torso',
    'tail',
    'leg_front',
    'leg_hind',
  };
  static const propNames = [
    'wand',
    'ball',
    'butterfly',
    'medkit',
    'heart',
  ];

  static final images = <String, ui.Image>{};
  static final repaintTick = ValueNotifier<int>(0);
  static bool _propsLoading = false;
  static final _loadedBreeds = <String>{};

  static void ensureLoaded([String breedId = 'cheese_tabby']) {
    if (!_propsLoading) {
      _propsLoading = true;
      for (final name in propNames) {
        _loadAsset(name, 'assets/cat_parts/$name.png');
      }
    }
    final b = breedId.isEmpty ? 'cheese_tabby' : breedId;
    if (_loadedBreeds.add(b)) {
      for (final name in bodyNames) {
        _loadAsset('$b/$name', 'assets/cat_parts/$b/$name.png');
      }
    }
    if (b != 'cheese_tabby' && _loadedBreeds.add('cheese_tabby')) {
      for (final name in bodyNames) {
        _loadAsset('cheese_tabby/$name', 'assets/cat_parts/cheese_tabby/$name.png');
      }
    }
  }

  static void _loadAsset(String cacheKey, String assetPath) {
    rootBundle.load(assetPath).then((data) {
      ui.decodeImageFromList(data.buffer.asUint8List(), (img) {
        images[cacheKey] = img;
        repaintTick.value++;
      });
    }).catchError((Object e) {
      debugPrint('NanoCatPart load $assetPath failed: $e');
    });
  }

  static ui.Image? getPart(String name, String breedId) {
    if (bodyNames.contains(name)) {
      return images['$breedId/$name'] ?? images['cheese_tabby/$name'] ?? images[name];
    }
    return images[name];
  }

  static bool isReady(String breedId) =>
      images['$breedId/torso'] != null || images['cheese_tabby/torso'] != null || images['torso'] != null;
}

/// 치즈 고양이의 8가지 상태/활동별 애니메이션 모드.
enum CatAnimMode {
  play('play', '놀고 있음', '놀이 중'),
  sleep('sleep', '자는 중', '꿀잠 중'),
  walk('walk', '산책 중', '산책 중'),
  hospital('hospital', '병원', '진료 중'),
  home('home', '캣타워 휴식', '집 휴식'),
  bath('bath', '목욕·샤워', '목욕 중'),
  eat('eat', '밥·간식', '식사 중'),
  groom('groom', '그루밍', '세수 중');

  const CatAnimMode(this.key, this.label, this.badgeLabel);
  final String key;
  final String label;
  final String badgeLabel;

  static CatAnimMode fromKey(String? raw) => switch (raw) {
        'walk' || '산책' || '산책 중' => CatAnimMode.walk,
        'hospital' || '병원' || '병원에 있어요' => CatAnimMode.hospital,
        'sleep' || '잠' || '자는 중' || '자리 비움' => CatAnimMode.sleep,
        'home' || '집' || '집에 있어요' || '캣타워' => CatAnimMode.home,
        'bath' || '목욕' || '목욕 중' || '샤워' => CatAnimMode.bath,
        'eat' || '밥' || '간식' || '식사' => CatAnimMode.eat,
        'groom' || '그루밍' || '세수' => CatAnimMode.groom,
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
    this.skin,
    this.breed,
  });

  final int confidence;
  final String cameraLabel;
  final CatAnimMode mode;
  final bool characterOnly;
  final String? skin;
  final CatBreedSpec? breed;

  @override
  State<AnimatedCatScene> createState() => _AnimatedCatSceneState();
}

class _AnimatedCatSceneState extends State<AnimatedCatScene> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _elapsed = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _NanoCatParts.ensureLoaded();
    _ticker = createTicker((d) => _elapsed.value = d.inMilliseconds)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([PairingStore.instance, _NanoCatParts.repaintTick]),
      builder: (context, _) {
        final effectiveSkin = widget.skin != null
            ? PairingStore.normalizeSkin(widget.skin)
            : PairingStore.instance.catSkin;
        final effectiveBreed = widget.breed ?? CatBreeds.byId(PairingStore.instance.catBreed);
        if (effectiveSkin == 'nanobanana') {
          _NanoCatParts.ensureLoaded(effectiveBreed.id);
        }
        return CustomPaint(
          painter: CatScenePainter(
            _elapsed,
            widget.confidence,
            widget.cameraLabel,
            mode: widget.mode,
            characterOnly: widget.characterOnly,
            skin: effectiveSkin,
            partsVersion: _NanoCatParts.repaintTick.value,
            breed: effectiveBreed,
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class CatScenePainter extends CustomPainter {
  CatScenePainter(
    this.elapsed,
    this.confidence,
    this.cameraLabel, {
    this.mode = CatAnimMode.play,
    this.characterOnly = false,
    this.skin = 'nanobanana',
    this.partsVersion = 0,
    this.breed,
  }) : super(repaint: elapsed);

  final ValueListenable<int> elapsed;
  final int confidence;
  final String cameraLabel;
  final CatAnimMode mode;
  final bool characterOnly;
  final String skin;
  final int partsVersion;
  final CatBreedSpec? breed;

  static const w = 320.0;
  static const h = 160.0;
  static const overlayW = 216.0;
  static const overlayH = 136.0;
  static const _nanoW = 240.0;
  static const _nanoH = 190.0;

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
    final breedId = breed?.id ?? 'cheese_tabby';
    if (skin == 'nanobanana') _NanoCatParts.ensureLoaded(breedId);
    final useNano = skin == 'nanobanana' && _NanoCatParts.isReady(breedId);

    if (characterOnly) {
      if (useNano) {
        final s = math.min(size.width / _nanoW, size.height / _nanoH);
        c.save();
        c.translate((size.width - _nanoW * s) / 2, (size.height - _nanoH * s) / 2);
        c.scale(s);
        _drawNanoActor(c, elapsed.value, mode, breedId);
        c.restore();
        return;
      }
      final s = math.min(size.width / overlayW, size.height / overlayH);
      c.save();
      c.translate((size.width - overlayW * s) / 2, (size.height - overlayH * s) / 2);
      c.scale(s);
      c.translate(-48, -20);
      VectorCatRenderer.drawActor(
        c,
        elapsed.value,
        mode,
        breed: breed ?? CatBreeds.cheeseTabby,
        overlayOnly: true,
      );
      c.restore();
      return;
    }

    final s = math.max(size.width / w, size.height / h);
    c.save();
    c.clipRect(Offset.zero & size);
    c.translate((size.width - w * s) / 2, (size.height - h * s) / 2);
    c.scale(s);
    drawScene(c, elapsed.value, confidence, cameraLabel, mode: mode, skin: skin, breed: breed);
    c.restore();
  }

  @override
  bool shouldRepaint(CatScenePainter old) =>
      old.confidence != confidence ||
      old.cameraLabel != cameraLabel ||
      old.mode != mode ||
      old.characterOnly != characterOnly ||
      old.skin != skin ||
      old.partsVersion != partsVersion ||
      old.breed?.id != breed?.id;

  static void drawScene(
    Canvas c,
    int ms,
    int confidence,
    String cameraLabel, {
    CatAnimMode mode = CatAnimMode.play,
    String skin = 'nanobanana',
    CatBreedSpec? breed,
  }) {
    final p = Paint()..isAntiAlias = true;

    final colors = switch (mode) {
      CatAnimMode.play => const [Color(0xFF242D3B), Color(0xFF181F29)],
      CatAnimMode.sleep => const [Color(0xFF1B2234), Color(0xFF121724)],
      CatAnimMode.walk => const [Color(0xFF1E332B), Color(0xFF15241E)],
      CatAnimMode.hospital => const [Color(0xFF232D3B), Color(0xFF19212C)],
      CatAnimMode.home => const [Color(0xFF2D2722), Color(0xFF1D1916)],
      CatAnimMode.bath => const [Color(0xFF1C2D3E), Color(0xFF13202E)],
      CatAnimMode.eat => const [Color(0xFF2B2836), Color(0xFF1B1924)],
      CatAnimMode.groom => const [Color(0xFF2F2822), Color(0xFF1E1A16)],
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

    final breedId = breed?.id ?? 'cheese_tabby';
    if (skin == 'nanobanana' && _NanoCatParts.isReady(breedId)) {
      c.save();
      c.translate(69.6, 23.0);
      c.scale(0.72);
      _drawNanoActor(c, ms, mode, breedId);
      c.restore();
    } else {
      VectorCatRenderer.drawActor(
        c,
        ms,
        mode,
        breed: breed ?? CatBreeds.cheeseTabby,
        overlayOnly: false,
      );
    }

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
      CatAnimMode.home => const Color(0xFFFF9F2E),
      CatAnimMode.bath => const Color(0xFF3182F6),
      CatAnimMode.eat => const Color(0xFFFF7A90),
      CatAnimMode.groom => const Color(0xFFF5A623),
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

  // ---------------- 0-NANO. 나노바나나 파츠 리깅 스킨 ----------------

  static final Paint _imgPaint = Paint()
    ..isAntiAlias = true
    ..filterQuality = FilterQuality.high;
  static final Paint _darkLimbPaint = Paint()
    ..isAntiAlias = true
    ..filterQuality = FilterQuality.high
    ..colorFilter = const ColorFilter.mode(Color(0x346B3A0A), BlendMode.srcATop);

  static String _activeNanoBreed = 'cheese_tabby';

  static void _drawNanoActor(Canvas c, int ms, CatAnimMode mode, [String breedId = 'cheese_tabby']) {
    _activeNanoBreed = breedId;
    final t = ms / 1000.0;
    switch (mode) {
      case CatAnimMode.sleep:
        _drawNanoSleep(c, t);
      case CatAnimMode.walk:
        _drawNanoWalk(c, t, ms);
      case CatAnimMode.hospital:
        _drawNanoHospital(c, t);
      case CatAnimMode.home:
        _drawNanoHome(c, t);
      case CatAnimMode.bath:
        _drawNanoBath(c, t, ms);
      case CatAnimMode.eat:
        _drawNanoEat(c, t);
      case CatAnimMode.groom:
        _drawNanoGroom(c, t);
      case CatAnimMode.play:
        _drawNanoPlay(c, t);
    }
  }

  static void _drawNanoPartPivoted(
    Canvas c,
    String name,
    double worldPivotX,
    double worldPivotY,
    double drawW,
    double drawH,
    double pivotNormX,
    double pivotNormY,
    double rotDeg, {
    bool darken = false,
  }) {
    final img = _NanoCatParts.getPart(name, _activeNanoBreed);
    if (img == null) return;
    final px = drawW * pivotNormX;
    final py = drawH * pivotNormY;
    c.save();
    c.translate(worldPivotX, worldPivotY);
    if (rotDeg.abs() > 0.001) c.rotate(_rad(rotDeg));
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    final dst = Rect.fromLTWH(-px, -py, drawW, drawH);
    if (darken) {
      c.saveLayer(dst, Paint()..color = const Color(0xD6FFFFFF));
      c.drawImageRect(img, src, dst, _darkLimbPaint);
      c.restore();
    } else {
      c.drawImageRect(img, src, dst, _imgPaint);
    }
    c.restore();
  }

  static void _drawNanoTorso(Canvas c, double x, double y, double w, double h, double sx, double sy) {
    final img = _NanoCatParts.getPart('torso', _activeNanoBreed);
    if (img == null) return;
    c.save();
    c.translate(x + w * 0.5, y + h);
    c.scale(sx, sy);
    c.translate(-(x + w * 0.5), -(y + h));
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(x, y, w, h),
      _imgPaint,
    );
    c.restore();
  }

  static void _drawNanoPlay(Canvas c, double t) {
    final tailRot = math.sin(t * 4.4) * 14.0;
    final wandRot = -6.0 + math.sin(t * 2.8) * 10.0;
    final armRaise = math.max(0.0, math.sin(t * 5.0));
    final armRot = armRaise * 50.0;
    final bodyBob = -math.sin(t * 2.5).abs() * 2.2;
    final headRot = math.sin(t * 2.5) * 4.0 - armRaise * 3.5;
    final ballSlide = math.sin(t * 2.5) * 8.0;
    final ballSpin = math.sin(t * 2.5) * -35.0;

    final shadow = Paint()..color = const Color(0x28191F28);
    c.drawOval(Rect.fromCenter(center: const Offset(144, 168), width: 116, height: 17), shadow);
    c.drawOval(Rect.fromCenter(center: Offset(62 + ballSlide, 169), width: 40, height: 11), shadow);

    _drawNanoPartPivoted(c, 'wand', 20, 82, 64, 68, 0.14, 0.88, wandRot);
    _drawNanoPartPivoted(c, 'leg_front', 108, 127 + bodyBob, 17, 41, 0.50, 0.18, 6.0, darken: true);
    _drawNanoPartPivoted(c, 'tail', 184, 122 + bodyBob, 40, 52, 0.18, 0.88, tailRot);
    _drawNanoTorso(c, 85, 96 + bodyBob, 114, 60, 1.0, 1.0);
    _drawNanoPartPivoted(c, 'leg_hind', 174, 127 + bodyBob, 25, 44, 0.50, 0.22, -6.0);
    _drawNanoPartPivoted(c, 'leg_front', 123, 126 + bodyBob, 18, 44, 0.50, 0.18, armRot);
    _drawNanoPartPivoted(c, 'head', 110, 108 + bodyBob, 100, 81, 0.52, 0.86, headRot);
    _drawNanoPartPivoted(c, 'ball', 62 + ballSlide, 155, 42, 30, 0.42, 0.50, ballSpin);
  }

  static void _drawNanoSleep(Canvas c, double t) {
    final breath = (math.sin(t * 2.0) + 1.0) * 0.5;
    final sx = 1.0 + breath * 0.024;
    final sy = 1.0 - breath * 0.028;
    final headNod = -3.0 + breath * 2.2;
    final tailRot = 72.0 + math.sin(t * 1.4) * 4.5;

    final shadow = Paint()..color = const Color(0x28191F28);
    c.drawOval(Rect.fromCenter(center: const Offset(126, 169), width: 176, height: 22), shadow);
    final cushionRect = Rect.fromCenter(center: const Offset(126, 148), width: 168, height: 48);
    c.drawOval(cushionRect, Paint()..color = const Color(0xFFCEE2FA));
    c.drawOval(
      cushionRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0xFFA6C1E0),
    );
    c.drawOval(Rect.fromCenter(center: const Offset(126, 143), width: 148, height: 32), Paint()..color = const Color(0xFFEBF3FE));
    _stroke(c, 'M84,150 Q126,162 168,150', const Color(0xFFB2CCEA), 1.6);

    _drawNanoPartPivoted(c, 'tail', 178, 138, 38, 50, 0.18, 0.88, tailRot);
    _drawNanoTorso(c, 85, 100, 114, 60, sx, sy);
    _drawNanoPartPivoted(c, 'leg_front', 128, 146, 16, 36, 0.50, 0.18, 84.0, darken: true);
    _drawNanoPartPivoted(c, 'leg_front', 142, 148, 16, 36, 0.50, 0.18, 86.0);

    const hx = 108.0;
    final hy = 123.0 - breath * 1.6;
    _drawNanoPartPivoted(c, 'head_sleep', hx, hy, 100, 81, 0.52, 0.86, headNod);

    final bubR = 4.2 + breath * 4.2;
    final bx = hx - 20.0 - breath * 2.0;
    final by = hy - 14.0 - breath * 1.5;
    c.drawCircle(Offset(bx, by), bubR, Paint()..color = const Color(0x91D2EAFF));
    c.drawCircle(
      Offset(bx, by),
      bubR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xDCFFFFFF),
    );
    c.drawCircle(Offset(bx - bubR * 0.3, by - bubR * 0.3), 1.4, Paint()..color = const Color(0xFFFFFFFF));

    void drawZ(double x0, double y0, double offset, double fs) {
      final cyc = (t * 0.42 + offset) % 1.0;
      final alpha = (math.sin(cyc * math.pi) * 230).clamp(30, 230).toInt();
      _text('Z', fs, Color.fromARGB(alpha, 107, 124, 255), bold: true)
          .paint(c, Offset(x0 + cyc * 6.0, y0 - cyc * 16.0));
    }

    drawZ(164, 54, 0.0, 17);
    drawZ(184, 36, 0.5, 13);
  }

  static void _drawNanoWalk(Canvas c, double t, int ms) {
    final phase = t * 7.2;
    final swing = math.sin(phase) * 24.0;
    final bob = -math.sin(phase).abs() * 4.5;
    final tilt = math.cos(phase) * 2.2;
    final tailRot = -6.0 + math.sin(phase * 0.8) * 12.0;

    c.drawOval(Rect.fromCenter(center: const Offset(140, 169), width: 120, height: 17), Paint()..color = const Color(0x28191F28));

    _ovalAt(c, 62 + ((ms / 15) % 140), 167, 5.0, 2.2, const Color(0xFF2EB875), -15);
    _ovalAt(c, 62 + (((ms + 1100) / 15) % 140), 170, 4.2, 2.0, const Color(0xFF1F9A5C), 14);

    _drawNanoPartPivoted(c, 'leg_front', 104, 127 + bob, 17, 42, 0.50, 0.18, swing, darken: true);
    _drawNanoPartPivoted(c, 'leg_hind', 158, 125 + bob, 24, 43, 0.50, 0.22, -swing, darken: true);
    _drawNanoPartPivoted(c, 'tail', 184, 114 + bob, 38, 50, 0.18, 0.88, tailRot);

    c.save();
    _rotate(c, tilt, 142, 124 + bob);
    _drawNanoTorso(c, 85, 92 + bob, 114, 60, 1.0, 1.0);
    final tx = 85.0;
    final ty = 92.0 + bob;
    final strap = Path()
      ..moveTo(tx + 12, ty + 16)
      ..cubicTo(tx + 20, ty + 38, tx + 34, ty + 52, tx + 50, ty + 56);
    c.drawPath(
      strap,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF208C56),
    );
    c.drawPath(
      strap,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF2EB875),
    );
    final bellC = Offset(tx + 16, ty + 36);
    c.drawCircle(bellC, 5.5, Paint()..color = const Color(0xFFFFC233));
    c.drawCircle(
      bellC,
      5.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFFB87400),
    );
    c.drawCircle(Offset(bellC.dx, bellC.dy + 1.5), 1.4, Paint()..color = const Color(0xFF8C5200));
    c.restore();

    _drawNanoPartPivoted(c, 'leg_front', 124, 127 + bob, 18, 44, 0.50, 0.18, -swing);
    _drawNanoPartPivoted(c, 'leg_hind', 174, 126 + bob, 25, 44, 0.50, 0.22, swing);
    _drawNanoPartPivoted(c, 'head', 109, 103 + bob * 0.85, 100, 81, 0.52, 0.86, math.sin(phase) * 3.5);

    final bfx = 44.0 + math.sin(t * 2.8) * 6.0;
    final bfy = 44.0 + math.cos(t * 3.6) * 7.0;
    final wingFlap = 0.48 + 0.52 * math.sin(t * 14.0).abs();
    final bf = _NanoCatParts.images['butterfly'];
    if (bf != null) {
      c.save();
      c.translate(bfx, bfy);
      c.scale(wingFlap, 1.0);
      c.drawImageRect(
        bf,
        Rect.fromLTWH(0, 0, bf.width.toDouble(), bf.height.toDouble()),
        const Rect.fromLTWH(-18, -18, 36, 36),
        _imgPaint,
      );
      c.restore();
    }
  }

  static void _drawNanoHospital(Canvas c, double t) {
    final breath = (math.sin(t * 2.2) + 1.0) * 0.5;
    final headRot = math.sin(t * 1.9) * 3.8;
    final tailRot = -8.0 + math.sin(t * 2.2) * 5.0;
    final heartScale = 0.90 + 0.14 * math.sin(t * 4.5);
    final heartBob = math.sin(t * 2.4) * 3.5;

    final shadow = Paint()..color = const Color(0x28191F28);
    c.drawOval(Rect.fromCenter(center: const Offset(144, 168), width: 116, height: 17), shadow);
    c.drawOval(Rect.fromCenter(center: const Offset(48, 166), width: 48, height: 12), shadow);

    final med = _NanoCatParts.images['medkit'];
    if (med != null) {
      c.drawImageRect(
        med,
        Rect.fromLTWH(0, 0, med.width.toDouble(), med.height.toDouble()),
        const Rect.fromLTWH(26, 118, 44, 52),
        _imgPaint,
      );
    }

    const headPx = 112.0;
    const headPy = 109.0;
    final coneRim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = const Color(0xD959A5FF);
    final coneBackRect = Rect.fromCenter(center: const Offset(headPx - 2, headPy - 34), width: 112, height: 82);
    c.save();
    _rotate(c, headRot, headPx, headPy);
    c.drawOval(coneBackRect, Paint()..color = const Color(0x30CBE6FF));
    c.drawOval(coneBackRect, coneRim);
    c.restore();

    _drawNanoPartPivoted(c, 'leg_front', 110, 128, 17, 41, 0.50, 0.18, 4.0, darken: true);
    _drawNanoPartPivoted(c, 'tail', 184, 124, 38, 50, 0.18, 0.88, tailRot);
    _drawNanoTorso(c, 87, 98, 112, 59, 1.0 + breath * 0.012, 1.0 - breath * 0.014);
    _drawNanoPartPivoted(c, 'leg_hind', 174, 128, 25, 44, 0.50, 0.22, -6.0);
    _drawNanoPartPivoted(c, 'leg_front', 125, 127, 18, 44, 0.50, 0.18, -4.0);

    c.save();
    _rotate(c, headRot, headPx, headPy);
    _drawNanoPartPivoted(c, 'head', headPx, headPy, 100, 81, 0.52, 0.86, 0);

    c.save();
    _rotate(c, 16, headPx + 14, headPy - 56);
    final bandR = RRect.fromLTRBR(headPx + 3, headPy - 62, headPx + 25, headPy - 52, const Radius.circular(4));
    c.drawRRect(bandR, Paint()..color = const Color(0xFFFFF8EC));
    c.drawRRect(
      bandR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFFC98A52),
    );
    final red = Paint()..color = const Color(0xFFF04452);
    c.drawRRect(RRect.fromLTRBR(headPx + 12.5, headPy - 59.5, headPx + 15.5, headPy - 54.5, const Radius.circular(1)), red);
    c.drawRRect(RRect.fromLTRBR(headPx + 11.5, headPy - 58.5, headPx + 16.5, headPy - 55.5, const Radius.circular(1)), red);
    c.restore();

    final frontCollar = Path()
      ..moveTo(headPx - 54, headPy - 20)
      ..cubicTo(headPx - 36, headPy + 12, headPx + 30, headPy + 12, headPx + 48, headPy - 20)
      ..lineTo(headPx + 34, headPy - 12)
      ..cubicTo(headPx + 20, headPy + 2, headPx - 24, headPy + 2, headPx - 38, headPy - 12)
      ..close();
    c.drawPath(frontCollar, Paint()..color = const Color(0x5EBFE0FF));
    c.drawPath(frontCollar, coneRim);
    c.restore();

    _drawNanoPartPivoted(c, 'heart', 186, 42 + heartBob, 24 * heartScale, 22 * heartScale, 0.5, 0.5, 0);
  }

  static void _drawNanoHome(Canvas c, double t) {
    final p = Paint()..isAntiAlias = true;
    final tailRot = 68.0 + math.sin(t * 2.0) * 8.0;
    final pomRot = math.sin(t * 2.4) * 10.0;
    c.drawOval(Rect.fromCenter(center: const Offset(132, 174), width: 170, height: 18), Paint()..color = const Color(0x28191F28));
    c.drawRRect(RRect.fromLTRBR(52, 160, 212, 174, const Radius.circular(6)), p..color = const Color(0xFFD6A87C));
    c.drawRRect(RRect.fromLTRBR(78, 126, 94, 162, const Radius.circular(3)), p..color = const Color(0xFFC49263));
    c.drawRRect(RRect.fromLTRBR(172, 126, 188, 162, const Radius.circular(3)), p..color = const Color(0xFFC49263));
    c.drawRRect(RRect.fromLTRBR(56, 114, 212, 128, const Radius.circular(6)), p..color = const Color(0xFFD6A87C));
    c.drawRRect(RRect.fromLTRBR(56, 110, 212, 118, const Radius.circular(4)), p..color = const Color(0xFFF5EBDC));
    c.save();
    _rotate(c, pomRot, 200, 126);
    c.drawLine(const Offset(200, 126), const Offset(200, 146), Paint()..color = const Color(0xFF9CA3AF)..strokeWidth = 1.6);
    c.drawCircle(const Offset(200, 150), 6.5, p..color = const Color(0xFF59A5FF));
    c.restore();

    _drawNanoPartPivoted(c, 'tail', 178, 98, 38, 50, 0.18, 0.88, tailRot);
    _drawNanoTorso(c, 82, 60, 114, 60, 1.0, 1.0);
    _drawNanoPartPivoted(c, 'leg_front', 102, 108, 16, 36, 0.50, 0.18, 80.0, darken: true);
    _drawNanoPartPivoted(c, 'leg_front', 120, 110, 16, 36, 0.50, 0.18, 84.0);
    _drawNanoPartPivoted(c, 'head', 108, 76, 100, 81, 0.52, 0.86, math.sin(t * 1.5) * 2.5);
  }

  static void _drawNanoBath(Canvas c, double t, int ms) {
    final p = Paint()..isAntiAlias = true;
    final tilt = math.sin(t * 2.5) * 4.0;
    c.drawOval(Rect.fromCenter(center: const Offset(132, 174), width: 164, height: 18), Paint()..color = const Color(0x28191F28));
    _stroke(c, 'M24,36 L44,36 L58,48', const Color(0xFF94A3B8), 4.5);
    c.save();
    _rotate(c, -30, 62, 52);
    c.drawRRect(RRect.fromLTRBR(52, 47, 72, 57, const Radius.circular(4)), p..color = const Color(0xFFCBD5E1));
    c.restore();
    for (var i = 0; i < 4; i++) {
      final cyc = ((ms + i * 175) % 700) / 700.0;
      c.drawOval(
        Rect.fromCenter(center: Offset(66 + i * 9.0 + cyc * 14, 60 + cyc * 48), width: 3.4, height: 6.2),
        p..color = Color.fromARGB(((1 - cyc) * 210).round().clamp(40, 210), 96, 185, 255),
      );
    }
    _drawNanoTorso(c, 84, 72, 110, 58, 1.0, 1.0);
    _drawNanoPartPivoted(c, 'head', 110, 86, 100, 81, 0.52, 0.86, tilt);
    for (final f in const [Offset(100, 26), Offset(110, 22), Offset(120, 26)]) {
      c.drawCircle(f, 7.5, p..color = const Color(0xFFFFFFFF));
    }
    c.drawRRect(RRect.fromLTRBR(56, 114, 210, 168, const Radius.circular(20)), p..color = const Color(0xFF8CC4FF));
    c.drawRRect(RRect.fromLTRBR(50, 108, 216, 122, const Radius.circular(7)), p..color = const Color(0xFFF8FAFC));
    for (final x in [72.0, 92.0, 112.0, 134.0, 156.0]) {
      c.drawCircle(Offset(x, 110), 8.5, p..color = const Color(0xFFFFFFFF));
    }
    c.drawOval(const Rect.fromLTRB(176, 100, 198, 112), p..color = const Color(0xFFFFD43B));
    c.drawCircle(const Offset(182, 98), 5.5, p..color = const Color(0xFFFFD43B));
  }

  static void _drawNanoEat(Canvas c, double t) {
    final p = Paint()..isAntiAlias = true;
    final nod = math.sin(t * 7.0) * 5.0;
    c.drawOval(Rect.fromCenter(center: const Offset(144, 168), width: 116, height: 17), Paint()..color = const Color(0x28191F28));
    c.drawOval(const Rect.fromLTRB(40, 146, 76, 160), p..color = const Color(0xFFD98A3C));
    c.drawRRect(RRect.fromLTRBR(36, 152, 80, 170, const Radius.circular(7)), p..color = const Color(0xFF59A5FF));
    _drawNanoPartPivoted(c, 'leg_front', 108, 127, 17, 41, 0.50, 0.18, 6.0, darken: true);
    _drawNanoPartPivoted(c, 'tail', 184, 122, 40, 52, 0.18, 0.88, math.sin(t * 5.2) * 14.0);
    _drawNanoTorso(c, 85, 98, 114, 60, 1.0, 1.0);
    _drawNanoPartPivoted(c, 'leg_hind', 174, 127, 25, 44, 0.50, 0.22, -6.0);
    _drawNanoPartPivoted(c, 'leg_front', 123, 126, 18, 44, 0.50, 0.18, -8.0);
    _drawNanoPartPivoted(c, 'head', 96, 126 + nod * 0.4, 100, 81, 0.52, 0.86, -14.0 + nod);
    _drawNanoPartPivoted(c, 'heart', 142, 42 - (t * 14 % 14), 18, 16, 0.5, 0.5, 0);
  }

  static void _drawNanoGroom(Canvas c, double t) {
    final p = Paint()..isAntiAlias = true;
    final pawRub = -112.0 + math.sin(t * 5.2) * 10.0;
    final headRot = -6.0 + math.sin(t * 5.2) * 4.0;
    c.drawOval(Rect.fromCenter(center: const Offset(132, 170), width: 148, height: 18), Paint()..color = const Color(0x28191F28));
    c.drawOval(const Rect.fromLTRB(64, 140, 200, 168), p..color = const Color(0xFFFFE4C4));
    _drawNanoPartPivoted(c, 'tail', 180, 134, 38, 50, 0.18, 0.88, 64.0 + math.sin(t * 2.0) * 6.0);
    _drawNanoTorso(c, 86, 98, 112, 58, 1.0, 1.0);
    _drawNanoPartPivoted(c, 'leg_hind', 170, 128, 25, 44, 0.50, 0.22, -6.0);
    _drawNanoPartPivoted(c, 'leg_front', 118, 124, 18, 42, 0.50, 0.18, pawRub);
    _drawNanoPartPivoted(c, 'head_sleep', 110, 108, 100, 81, 0.52, 0.86, headRot);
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

  static void _fill(Canvas c, String d, Color color) => c.drawPath(_path(d), Paint()..color = color);

  static void _stroke(Canvas c, String d, Color color, double width) => c.drawPath(
        _path(d),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );

  static void _ovalAt(Canvas c, double cx, double cy, double rx, double ry, Color color, [double rot = 0]) {
    c.save();
    c.translate(cx, cy);
    c.rotate(_rad(rot));
    c.drawOval(Rect.fromLTRB(-rx, -ry, rx, ry), Paint()..color = color);
    c.restore();
  }
}
