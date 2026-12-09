import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../activity/activity_store.dart';

/// 활동 탭: 오늘 활동 기록 버튼 + 달성 뱃지 모음.
class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ActivityStore.instance;
    final theme = Theme.of(context);
    final now = DateTime.now();
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('활동', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('오늘 ${now.month}월 ${now.day}일 · 뱃지 ${store.earnedCount}/${badgeDefs.length}개',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              Text('오늘 기록하기', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.8,
                children: [for (final k in ActivityKind.values) _RecordButton(kind: k)],
              ),
              const SizedBox(height: 6),
              Text('누르면 +1, 길게 누르면 오늘 기록 1번 취소',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 24),
              Text('뱃지', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.78,
                children: [for (final b in badgeDefs) _BadgeTile(badge: b)],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.kind});

  final ActivityKind kind;

  @override
  Widget build(BuildContext context) {
    final store = ActivityStore.instance;
    final scheme = Theme.of(context).colorScheme;
    final n = store.count(kind);
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          final fresh = store.record(kind);
          for (final b in fresh) {
            showBadgeEarned(context, b);
          }
        },
        onLongPress: n == 0
            ? null
            : () {
                store.undo(kind);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text('${kind.label} 기록 1번 취소했어요')));
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Text(kind.emoji, style: const TextStyle(fontSize: 32)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(kind.label,
                        style: TextStyle(fontWeight: FontWeight.bold, color: scheme.onPrimaryContainer)),
                    Text('오늘 $n번', style: TextStyle(color: scheme.onPrimaryContainer)),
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

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge});

  final BadgeDef badge;

  @override
  Widget build(BuildContext context) {
    final store = ActivityStore.instance;
    final scheme = Theme.of(context).colorScheme;
    final got = store.earned(badge.id);
    final times = store.earnedDays(badge.id).length;
    final (cur, goal) = store.progress(badge);
    // 반복 뱃지는 오늘 진행도, 한 번짜리는 받은 뒤엔 꽉 찬 상태로.
    final ratio = (got && !badge.repeatable) ? 1.0 : (cur / goal).clamp(0.0, 1.0);
    return Material(
      color: got ? scheme.tertiaryContainer : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showDetail(context),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Opacity(
                    opacity: got ? 1 : 0.3,
                    child: Text(badge.emoji, style: const TextStyle(fontSize: 36)),
                  ),
                  if (badge.repeatable && times > 0)
                    Positioned(
                      right: -14,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: scheme.tertiary, borderRadius: BorderRadius.circular(10)),
                        child: Text('×$times',
                            style: TextStyle(fontSize: 11, color: scheme.onTertiary, fontWeight: FontWeight.bold)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(badge.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Text(badge.description,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: ratio, minHeight: 5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    final store = ActivityStore.instance;
    final days = store.earnedDays(badge.id);
    final (cur, goal) = store.progress(badge);
    final progressLabel = switch (badge.type) {
      BadgeType.daily || BadgeType.allInDay => '오늘 $cur / $goal',
      BadgeType.total => '지금까지 $cur / $goal',
      BadgeType.streak => '연속 $cur일 / $goal일',
    };
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(badge.emoji, style: const TextStyle(fontSize: 64)),
            const SizedBox(height: 8),
            Text(badge.title, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(badge.description),
            const SizedBox(height: 12),
            Text(progressLabel),
            const SizedBox(height: 4),
            Text(
              days.isEmpty
                  ? '아직 못 받았어요'
                  : badge.repeatable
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

/// 뱃지 받았을 때 축하 창.
void showBadgeEarned(BuildContext context, BadgeDef badge) {
  HapticFeedback.mediumImpact();
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Text(badge.emoji, style: const TextStyle(fontSize: 56)),
      title: Text('뱃지 획득! ${badge.title}'),
      content: Text(badge.description, textAlign: TextAlign.center),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('좋아요'))],
    ),
  );
}
