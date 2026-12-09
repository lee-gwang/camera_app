import 'package:material_ui/material_ui.dart';

import '../home/home_models.dart';
import '../home/home_store.dart';
import 'medal.dart';
import 'toss_design.dart';

/// 달성 탭: 가족이 함께 모은 배지. 화이트 배경 + 토스 블루 요약 바 + 깔끔한 3열 배지 그리드.
class AchievementScreen extends StatelessWidget {
  const AchievementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = HomeStore.instance;
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: TossColors.white,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final earned = store.earnedCount;
            final total = achievementDefs.length;
            final ratio = total == 0 ? 0.0 : earned / total;
            return ListView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              children: [
                const Text(
                  '달성 배지',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: TossColors.ink900,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: TossColors.tileGray,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            '가족이 함께 모은 배지',
                            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: TossColors.ink700),
                          ),
                          const Spacer(),
                          Text(
                            '$earned / $total개',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: TossColors.blue),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 7,
                          backgroundColor: TossColors.border,
                          valueColor: const AlwaysStoppedAnimation<Color>(TossColors.blue),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!store.available || store.error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    store.error ?? '인터넷에 연결돼야 가족과 같이 모을 수 있어요',
                    style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 22),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 18,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.68,
                  children: [for (final a in achievementDefs) _MedalTile(a)],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MedalTile extends StatelessWidget {
  const _MedalTile(this.a);
  final AchievementDef a;

  @override
  Widget build(BuildContext context) {
    final store = HomeStore.instance;
    final got = store.earned(a.id);
    final times = store.earnedDays(a.id).length;
    final (cur, goal) = store.progress(a);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _detail(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Medal(icon: a.icon, tier: a.tier, earned: got, size: 74, progress: cur / goal),
                if (a.repeatable && times > 1)
                  Positioned(
                    right: -4,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: TossColors.blue,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '×$times',
                        style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              a.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: got ? TossColors.ink900 : TossColors.ink500,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              got && (!a.repeatable || cur >= goal) ? '달성 완료' : '$cur / $goal',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: got ? FontWeight.w600 : FontWeight.w500,
                color: got ? TossColors.blue : TossColors.ink500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _detail(BuildContext context) {
    final store = HomeStore.instance;
    final days = store.earnedDays(a.id);
    final (cur, goal) = store.progress(a);
    final progressLabel = switch (a.type) {
      AchievementType.daily || AchievementType.family => '오늘 $cur / $goal',
      AchievementType.total => '지금까지 $cur / $goal',
      AchievementType.streak => '연속 $cur일 / $goal일',
    };
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 34),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Medal(icon: a.icon, tier: a.tier, earned: days.isNotEmpty, size: 112, progress: cur / goal),
            const SizedBox(height: 14),
            Text(
              a.title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: TossColors.ink900),
            ),
            const SizedBox(height: 4),
            Text(a.description, style: const TextStyle(fontSize: 14.5, color: TossColors.ink600)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: TossColors.tileGray,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                progressLabel,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: TossColors.ink700),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              days.isEmpty
                  ? '아직 달성하지 못했어요'
                  : a.repeatable
                      ? '${days.length}번 달성 · 첫 달성 ${days.first}'
                      : '${days.first} 달성',
              style: const TextStyle(color: TossColors.ink500, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
