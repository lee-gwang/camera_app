import 'package:material_ui/material_ui.dart';

import '../home/home_models.dart';
import '../home/home_store.dart';
import 'medal.dart';

/// 달성 탭: 가족이 함께 모은 메달. 기록 탭에서 상태를 고를 때마다 조건을 확인한다.
class AchievementScreen extends StatelessWidget {
  const AchievementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = HomeStore.instance;
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('달성', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                '가족이 함께 모아요 · ${store.earnedCount}/${achievementDefs.length}개',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              if (!store.available || store.error != null) ...[
                const SizedBox(height: 12),
                Text(store.error ?? '인터넷에 연결돼야 가족과 같이 모을 수 있어요',
                    style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 16,
                crossAxisSpacing: 8,
                childAspectRatio: 0.66,
                children: [for (final a in achievementDefs) _MedalTile(a)],
              ),
            ],
          ),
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
    final scheme = Theme.of(context).colorScheme;
    final got = store.earned(a.id);
    final times = store.earnedDays(a.id).length;
    final (cur, goal) = store.progress(a);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _detail(context),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Medal(icon: a.icon, tier: a.tier, earned: got, size: 78, progress: cur / goal),
              if (a.repeatable && times > 1)
                Positioned(
                  right: -6,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(10)),
                    child: Text('×$times',
                        style: TextStyle(fontSize: 11, color: scheme.onPrimary, fontWeight: FontWeight.bold)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(a.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: got ? null : scheme.onSurfaceVariant)),
          Text(
            got && (!a.repeatable || cur >= goal) ? '달성' : '$cur / $goal',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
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
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Medal(icon: a.icon, tier: a.tier, earned: days.isNotEmpty, size: 120, progress: cur / goal),
            const SizedBox(height: 12),
            Text(a.title, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(a.description),
            const SizedBox(height: 12),
            Text(progressLabel),
            const SizedBox(height: 4),
            Text(
              days.isEmpty
                  ? '아직 달성 못 했어요'
                  : a.repeatable
                      ? '${days.length}번 달성 · 처음 ${days.first}'
                      : '${days.first} 달성',
              style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
