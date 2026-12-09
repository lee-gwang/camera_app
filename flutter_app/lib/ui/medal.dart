import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../home/home_models.dart';

/// 게임 업적처럼 보이는 메달 (도장처럼 톱니 테두리 + 금속 그라데이션 + 리본 + 가운데 아이콘).
/// 못 받은 건 회색 + 자물쇠, [progress]가 있으면 바깥에 진행 링.
class Medal extends StatelessWidget {
  const Medal({super.key, required this.icon, required this.tier, required this.earned, this.size = 72, this.progress});

  final IconData icon;
  final MedalTier tier;
  final bool earned;
  final double size;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final p = _palette(earned ? tier : null);
    return SizedBox(
      width: size,
      height: size * 1.18,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned.fill(child: CustomPaint(painter: _MedalPainter(p, tier, progress: earned ? null : progress))),
          Positioned(
            top: size * 0.27,
            child: Icon(
              icon,
              size: size * 0.42,
              color: p.icon,
              shadows: [Shadow(color: p.shadow, blurRadius: 2, offset: Offset(0, size * 0.015))],
            ),
          ),
          if (!earned)
            Positioned(
              top: size * 0.66,
              right: size * 0.08,
              child: Container(
                padding: EdgeInsets.all(size * 0.035),
                decoration: const BoxDecoration(color: Color(0xFF5B5F66), shape: BoxShape.circle),
                child: Icon(Icons.lock_rounded, size: size * 0.16, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

class _Palette {
  const _Palette(this.light, this.mid, this.dark, this.rim, this.ribbonA, this.ribbonB, this.icon, this.shadow);
  final Color light, mid, dark, rim, ribbonA, ribbonB, icon, shadow;
}

_Palette _palette(MedalTier? t) => switch (t) {
      MedalTier.bronze => const _Palette(Color(0xFFF6C79A), Color(0xFFCD7F32), Color(0xFF8A4B16), Color(0xFF6B3A10),
          Color(0xFFD64545), Color(0xFF9E2B2B), Color(0xFFFFF4E8), Color(0x99512A08)),
      MedalTier.silver => const _Palette(Color(0xFFFFFFFF), Color(0xFFC3CAD3), Color(0xFF7D8794), Color(0xFF5A6370),
          Color(0xFF3D7BD9), Color(0xFF244E99), Color(0xFF39424E), Color(0x66FFFFFF)),
      MedalTier.gold => const _Palette(Color(0xFFFFF3B0), Color(0xFFF5C518), Color(0xFFB8860B), Color(0xFF8A6100),
          Color(0xFFE5484D), Color(0xFFA32025), Color(0xFF6B4A00), Color(0x88FFF8D6)),
      MedalTier.platinum => const _Palette(Color(0xFFF1FBFF), Color(0xFFA8E6F0), Color(0xFF4FA3B8), Color(0xFF2B6E80),
          Color(0xFF8E5CD9), Color(0xFF5A2FA0), Color(0xFF173F4A), Color(0x88FFFFFF)),
      null => const _Palette(Color(0xFFE4E6EA), Color(0xFFBFC3C9), Color(0xFF8D929A), Color(0xFF6E737B),
          Color(0xFFA7ABB2), Color(0xFF7F848C), Color(0xFF8D929A), Color(0x33FFFFFF)),
    };

class _MedalPainter extends CustomPainter {
  _MedalPainter(this.p, this.tier, {this.progress});

  final _Palette p;
  final MedalTier tier;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final c = Offset(w / 2, w / 2);
    final r = w * 0.46;

    // 1) 리본 꼬리 두 개 (메달 뒤, 아래로)
    for (final dir in [-1.0, 1.0]) {
      final top = c + Offset(dir * r * 0.32, r * 0.55);
      final path = Path()
        ..moveTo(top.dx - r * 0.2, top.dy)
        ..lineTo(top.dx + r * 0.2, top.dy)
        ..lineTo(top.dx + dir * r * 0.3 + r * 0.16, size.height)
        ..lineTo(top.dx + dir * r * 0.3, size.height - r * 0.18)
        ..lineTo(top.dx + dir * r * 0.3 - r * 0.16, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dir < 0 ? [p.ribbonA, p.ribbonB] : [p.ribbonB, p.ribbonA],
          ).createShader(path.getBounds()),
      );
    }

    // 2) 바깥 톱니 테두리 (등급마다 톱니 수가 다르다)
    final teeth = switch (tier) {
      MedalTier.bronze => 12,
      MedalTier.silver => 16,
      MedalTier.gold => 20,
      MedalTier.platinum => 24,
    };
    final outer = Path();
    for (var i = 0; i < teeth * 2; i++) {
      final a = -pi / 2 + i * pi / teeth;
      final rr = i.isEven ? r : r * 0.88;
      final pt = c + Offset(cos(a) * rr, sin(a) * rr);
      i == 0 ? outer.moveTo(pt.dx, pt.dy) : outer.lineTo(pt.dx, pt.dy);
    }
    outer.close();
    canvas.drawShadow(outer, Colors.black, w * 0.04, false);
    canvas.drawPath(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.light, p.mid, p.dark],
          stops: const [0, 0.5, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawPath(outer, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.012
      ..color = p.rim);

    // 3) 안쪽 원판 (반대 방향 그라데이션 → 움푹 들어간 느낌)
    final inner = r * 0.74;
    canvas.drawCircle(
      c,
      inner,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.1,
          colors: [p.light, p.mid, p.dark],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: c, radius: inner)),
    );
    // 도장 느낌의 이중 테
    canvas.drawCircle(c, inner, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.02
      ..color = p.rim);
    canvas.drawCircle(c, inner * 0.86, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.008
      ..color = p.rim.withValues(alpha: 0.55));

    // 4) 반짝임 (왼쪽 위 호)
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: inner * 0.78),
      pi * 1.05,
      pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.035
        ..color = Colors.white.withValues(alpha: 0.45),
    );

    // 5) 진행 링 (못 받은 메달)
    final pr = progress;
    if (pr != null && pr > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r + w * 0.02),
        -pi / 2,
        2 * pi * pr.clamp(0.0, 1.0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.035
          ..color = const Color(0xFFF4A259),
      );
    }
  }

  @override
  bool shouldRepaint(_MedalPainter old) => old.p != p || old.tier != tier || old.progress != progress;
}

/// 달성했을 때 뜨는 축하 창: 메달이 튀어나오며 돌고, 뒤에서 빛이 돈다.
Future<void> showAchievementEarned(BuildContext context, AchievementDef a) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '닫기',
      barrierColor: Colors.black.withValues(alpha: 0.6),
      transitionDuration: const Duration(milliseconds: 900),
      pageBuilder: (ctx, _, _) => _EarnedView(a),
      transitionBuilder: (ctx, anim, _, child) => child,
    );

class _EarnedView extends StatefulWidget {
  const _EarnedView(this.a);
  final AchievementDef a;

  @override
  State<_EarnedView> createState() => _EarnedViewState();
}

class _EarnedViewState extends State<_EarnedView> with TickerProviderStateMixin {
  late final _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();

  @override
  void dispose() {
    _pop.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final tierName = switch (a.tier) {
      MedalTier.bronze => '브론즈',
      MedalTier.silver => '실버',
      MedalTier.gold => '골드',
      MedalTier.platinum => '플래티넘',
    };
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Material(
        color: Colors.transparent,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 260,
                height: 260,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    RotationTransition(
                      turns: _spin,
                      child: CustomPaint(size: const Size(260, 260), painter: _RaysPainter(_palette(a.tier).mid)),
                    ),
                    ScaleTransition(
                      scale: CurvedAnimation(parent: _pop, curve: Curves.elasticOut),
                      child: RotationTransition(
                        turns: Tween(begin: -0.15, end: 0.0)
                            .animate(CurvedAnimation(parent: _pop, curve: Curves.easeOutBack)),
                        child: Medal(icon: a.icon, tier: a.tier, earned: true, size: 150),
                      ),
                    ),
                  ],
                ),
              ),
              FadeTransition(
                opacity: CurvedAnimation(parent: _pop, curve: const Interval(0.4, 1)),
                child: Column(
                  children: [
                    Text('달성!',
                        style: TextStyle(
                            color: _palette(a.tier).light,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 4)),
                    const SizedBox(height: 4),
                    Text(a.title,
                        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text('$tierName · ${a.description}', style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 20),
                    const Text('화면을 누르면 닫혀요', style: TextStyle(color: Colors.white38, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    const n = 14;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * pi / n;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + cos(a - 0.09) * r, c.dy + sin(a - 0.09) * r)
        ..lineTo(c.dx + cos(a + 0.09) * r, c.dy + sin(a + 0.09) * r)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(colors: [color.withValues(alpha: 0.55), color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) => old.color != color;
}
