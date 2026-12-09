import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../home/home_models.dart';
import '../home/home_store.dart';
import 'medal.dart';

/// 기록 탭: 반려동물의 지금 상태(산책·집·목욕·병원)를 고르면 가족 모두에게 보이고, 오늘 기록에 쌓인다.
class RecordScreen extends StatelessWidget {
  const RecordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = HomeStore.instance;
    final theme = Theme.of(context);
    final now = DateTime.now();
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final events = store.eventsOn(store.today).reversed.toList();
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('기록', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('${now.month}월 ${now.day}일 · 지금 상태를 고르면 가족에게도 보여요',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 16),
                if (!store.ready)
                  Text(
                    store.error ?? (store.available ? '가족 정보를 불러오는 중…' : '인터넷에 연결돼야 기록할 수 있어요'),
                    style: TextStyle(color: store.error != null ? theme.colorScheme.error : null),
                  )
                else ...[
                  const StatusBanner(),
                  const SizedBox(height: 16),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.6,
                    children: [for (final s in PetStatus.values) _StatusButton(s)],
                  ),
                  const SizedBox(height: 24),
                  Text('오늘 기록', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  if (events.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text('아직 기록이 없어요', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                    )
                  else
                    for (final e in events) _EventTile(e),
                  const SizedBox(height: 4),
                  Text('내가 남긴 기록은 길게 눌러서 지울 수 있어요',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 지금 상태 카드 (홈 탭에도 같이 보여준다).
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: HomeStore.instance,
        builder: (context, _) {
          final s = HomeStore.instance.status;
          final scheme = Theme.of(context).colorScheme;
          final color = s?.status.color ?? scheme.outline;
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: color,
                  child: Icon(s?.status.icon ?? Icons.help_outline_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s == null ? '아직 상태가 없어요' : '지금 ${s.status.nowText}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                      if (s != null)
                        Text('${s.byName} · ${_timeText(DateTime.fromMillisecondsSinceEpoch(s.at))}',
                            style: TextStyle(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _StatusButton extends StatelessWidget {
  const _StatusButton(this.s);
  final PetStatus s;

  @override
  Widget build(BuildContext context) {
    final store = HomeStore.instance;
    final current = store.status?.status == s;
    final n = store.countOn(store.today, s);
    return Material(
      color: current ? s.color : s.color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          HapticFeedback.lightImpact();
          final fresh = await store.setStatus(s);
          if (!context.mounted) return;
          for (final a in fresh) {
            HapticFeedback.mediumImpact();
            await showAchievementEarned(context, a);
            if (!context.mounted) return;
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(s.icon, size: 34, color: current ? Colors.white : s.color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.label,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 17, color: current ? Colors.white : null)),
                    Text('오늘 $n번', style: TextStyle(color: current ? Colors.white70 : null)),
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

class _EventTile extends StatelessWidget {
  const _EventTile(this.e);
  final PetEvent e;

  @override
  Widget build(BuildContext context) {
    final store = HomeStore.instance;
    final mine = e.by == store.uid;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(backgroundColor: e.status.color, child: Icon(e.status.icon, color: Colors.white)),
      title: Text(e.status.label, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text('${e.byName}${mine ? ' (나)' : ''}'),
      trailing: Text(_clock(e.time)),
      onLongPress: !mine
          ? null
          : () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text('${_clock(e.time)} ${e.status.label} 기록을 지울까요?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('지우기')),
                  ],
                ),
              );
              if (ok == true) store.deleteEvent(store.today, e);
            },
    );
  }
}

String _clock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _timeText(DateTime t) {
  final now = DateTime.now();
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  return sameDay ? '오늘 ${_clock(t)}' : '${t.month}/${t.day} ${_clock(t)}';
}
