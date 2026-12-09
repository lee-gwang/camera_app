import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../home/home_models.dart';
import 'toss_design.dart';

/// Toss 3D 플랫 스타일 달성 배지 (부드러운 매트 메탈 원판 + 미니 리본 + 진행 트랙).
class Medal extends StatelessWidget {
  const Medal({
    super.key,
    required this.icon,
    required this.tier,
    required this.earned,
    this.size = 72,
    this.progress,
  });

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
      height: size * 1.14,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _MedalPainter(p, earned: earned, progress: earned ? null : progress)),
          ),
          Positioned(
            top: size * 0.28,
            child: Icon(icon, size: size * 0.40, color: p.icon),
          ),
          if (!earned)
            Positioned(
              top: size * 0.65,
              right: size * 0.08,
              child: Container(
                padding: EdgeInsets.all(size * 0.045),
                decoration: BoxDecoration(
                  color: TossColors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: TossColors.border, width: 1),
                ),
                child: Icon(Icons.lock_rounded, size: size * 0.14, color: TossColors.ink500),
              ),
            ),
        ],
      ),
    );
  }
}

class _Palette {
  const _Palette(this.light, this.mid, this.dark, this.innerBg, this.ribbonA, this.ribbonB, this.icon);
  final Color light, mid, dark, innerBg, ribbonA, ribbonB, icon;
}

_Palette _palette(MedalTier? t) => switch (t) {
      MedalTier.bronze => const _Palette(
          Color(0xFFFFDFC2),
          Color(0xFFEC955A),
          Color(0xFFC96F35),
          Color(0xFFFFF3E8),
          Color(0xFFF56565),
          Color(0xFFD94444),
          Color(0xFFB85D24),
        ),
      MedalTier.silver => const _Palette(
          Color(0xFFF6F9FC),
          Color(0xFFCBD5E1),
          Color(0xFF94A3B8),
          Color(0xFFF8FAFC),
          Color(0xFF4D94FF),
          Color(0xFF2563EB),
          Color(0xFF475569),
        ),
      MedalTier.gold => const _Palette(
          Color(0xFFFFF3B0),
          Color(0xFFFFC436),
          Color(0xFFE59808),
          Color(0xFFFFFBEB),
          Color(0xFFF05650),
          Color(0xFFCF3630),
          Color(0xFFB87100),
        ),
      MedalTier.platinum => const _Palette(
          Color(0xFFE8F7FF),
          Color(0xFF74C0FF),
          Color(0xFF3B82F6),
          Color(0xFFF2FAFF),
          Color(0xFF7B6CFF),
          Color(0xFF5546E8),
          Color(0xFF1D4ED8),
        ),
      null => const _Palette(
          Color(0xFFF2F4F6),
          Color(0xFFE8EBEE),
          Color(0xFFDCE0E5),
          Color(0xFFF7F8FA),
          Color(0xFFE5E8EB),
          Color(0xFFD5D9DF),
          Color(0xFFB0B8C1),
        ),
    };

class _MedalPainter extends CustomPainter {
  _MedalPainter(this.p, {required this.earned, this.progress});

  final _Palette p;
  final bool earned;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final c = Offset(w / 2, w * 0.48);
    final r = w * 0.43;

    // 1) 깔끔한 둥근 리본 꼬리
    for (final dir in [-1.0, 1.0]) {
      final top = c + Offset(dir * r * 0.28, r * 0.56);
      final path = Path()
        ..moveTo(top.dx - r * 0.17, top.dy)
        ..lineTo(top.dx + r * 0.17, top.dy)
        ..lineTo(top.dx + dir * r * 0.24 + r * 0.14, size.height - w * 0.02)
        ..lineTo(top.dx + dir * r * 0.24, size.height - r * 0.16)
        ..lineTo(top.dx + dir * r * 0.24 - r * 0.14, size.height - w * 0.02)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [p.ribbonA, p.ribbonB],
          ).createShader(path.getBounds()),
      );
    }

    // 2) 매트 3D 베젤 원판
    if (earned) {
      canvas.drawCircle(
        c + Offset(0, w * 0.03),
        r,
        Paint()
          ..color = p.dark.withValues(alpha: 0.18)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.05),
      );
    }
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..isAntiAlias = true
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.light, p.mid, p.dark],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );

    // 3) 안쪽 밝은 메달 코어 (Toss 3D 플랫 스타일)
    final inner = r * 0.74;
    canvas.drawCircle(
      c,
      inner,
      Paint()
        ..isAntiAlias = true
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withValues(alpha: earned ? 0.95 : 0.7), p.innerBg],
        ).createShader(Rect.fromCircle(center: c, radius: inner)),
    );

    // 4) 은은한 상단 하이라이트 링
    if (earned) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.88),
        pi * 1.05,
        pi * 0.55,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.022
          ..color = Colors.white.withValues(alpha: 0.65),
      );
    }

    // 5) 미달성 진행 링 (토스 블루)
    final pr = progress;
    if (pr != null && pr > 0) {
      final ringRect = Rect.fromCircle(center: c, radius: r + w * 0.03);
      canvas.drawArc(
        ringRect,
        0,
        2 * pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.032
          ..color = TossColors.border,
      );
      canvas.drawArc(
        ringRect,
        -pi / 2,
        2 * pi * pr.clamp(0.0, 1.0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.032
          ..color = TossColors.blue,
      );
    }
  }

  @override
  bool shouldRepaint(_MedalPainter old) => old.p != p || old.earned != earned || old.progress != progress;
}

/// 달성 축하 다이얼로그.
Future<void> showAchievementEarned(BuildContext context, AchievementDef a) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '닫기',
      barrierColor: Colors.black.withValues(alpha: 0.55),
      transitionDuration: const Duration(milliseconds: 700),
      pageBuilder: (ctx, _, _) => _EarnedView(a),
      transitionBuilder: (ctx, anim, _, child) => child,
    );

class _EarnedView extends StatefulWidget {
  const _EarnedView(this.a);
  final AchievementDef a;

  @override
  State<_EarnedView> createState() => _EarnedViewState();
}

class _EarnedViewState extends State<_EarnedView> with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();

  @override
  void dispose() {
    _pop.dispose();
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
          child: ScaleTransition(
            scale: CurvedAnimation(parent: _pop, curve: Curves.easeOutBack),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
              decoration: BoxDecoration(
                color: TossColors.white,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Medal(icon: a.icon, tier: a.tier, earned: true, size: 120),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: TossColors.blueSoft,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '$tierName 달성',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: TossColors.blueText),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    a.title,
                    style: const TextStyle(color: TossColors.ink900, fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(a.description, style: const TextStyle(color: TossColors.ink500, fontSize: 14)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
