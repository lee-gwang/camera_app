import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../home/home_models.dart';
import '../home/home_store.dart';

/// 기록 탭: 버튼을 누르면 "지금부터" 그 상태가 시작되고, 다음 버튼을 누르면 끝난다.
/// 아래에 하루 타임라인이 "산책 32분 14:47 ~ 15:19"처럼 쌓인다. 가족 모두 같은 기록을 본다.
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  final store = HomeStore.instance;
  late DateTime _day = _today();
  Timer? _tick;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _isToday => _day == _today();

  @override
  void initState() {
    super.initState();
    // 진행 중인 구간의 "32분째"가 흐르게 30초마다 다시 그린다.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      // 자정이 지나면 오늘 화면을 새 날짜로 넘긴다.
      setState(() {
        if (_wasToday && !_isToday) _day = _today();
      });
    });
  }

  bool _wasToday = true;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _moveDay(int delta) {
    final next = DateTime(_day.year, _day.month, _day.day + delta);
    final oldest = _today().subtract(const Duration(days: HomeStore.historyDays));
    if (next.isAfter(_today()) || next.isBefore(oldest)) return;
    setState(() {
      _day = next;
      _wasToday = _isToday;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            if (!store.ready) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  store.error ?? (store.available ? '가족 정보를 불러오는 중…' : '인터넷에 연결돼야 기록할 수 있어요'),
                  style: TextStyle(color: store.error != null ? theme.colorScheme.error : null),
                ),
              );
            }
            final segs = store.segmentsOn(_day);
            final totals = store.totalsOn(_day);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                Row(
                  children: [
                    IconButton(onPressed: () => _moveDay(-1), icon: const Icon(Icons.chevron_left_rounded)),
                    Expanded(
                      child: Text(dateTitle(_day),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    ),
                    IconButton(
                      onPressed: _isToday ? null : () => _moveDay(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _Headline(isToday: _isToday, totals: totals),
                if (_isToday) ...[
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      for (final (i, s) in PetStatus.buttons.indexed) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(child: _StatusTile(s)),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                const Divider(height: 1),
                const SizedBox(height: 8),
                if (segs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      _isToday ? '버튼을 누르면 지금부터 기록이 시작돼요' : '이날은 기록이 없어요',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  )
                else
                  for (final s in segs) _SegmentRow(s),
                if (segs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('줄을 누르면 시작 시간을 고치거나 지울 수 있어요',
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

/// "산책 중 · 32분째" + 그날 상태별 합계.
class _Headline extends StatelessWidget {
  const _Headline({required this.isToday, required this.totals});

  final bool isToday;
  final Map<PetStatus, Duration> totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = HomeStore.instance.status;
    final big = theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold);
    final shown = [for (final p in PetStatus.values) if ((totals[p] ?? Duration.zero) > Duration.zero) p];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isToday)
          Text(
            s == null ? '아직 상태가 없어요' : '지금 ${s.status.nowText} · ${durationText(DateTime.now().difference(s.since))}째',
            style: big,
          )
        else
          Text('이날의 기록', style: big),
        if (isToday && s != null) ...[
          const SizedBox(height: 4),
          Text('${clockText(s.since)}부터 · ${s.byAi ? 'AI가 판단' : '${s.byName}님이 시작'}',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        ],
        if (shown.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in shown)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: p.color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(p.icon, size: 16, color: p.color),
                      const SizedBox(width: 4),
                      Text('${p.label} ${durationText(totals[p]!)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 상태 버튼 (지금 상태면 테두리 강조). 누르면 지금 시각부터 그 상태 시작.
class _StatusTile extends StatelessWidget {
  const _StatusTile(this.s);
  final PetStatus s;

  @override
  Widget build(BuildContext context) {
    final store = HomeStore.instance;
    final current = store.status?.status == s;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: current ? s.color.withValues(alpha: 0.14) : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: current ? s.color : Colors.transparent, width: 2.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: current
            ? null
            : () {
                HapticFeedback.lightImpact();
                store.setStatus(s);
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Icon(s.icon, size: 32, color: s.color),
              const SizedBox(height: 6),
              Text(s.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 타임라인 한 줄: 아이콘 · "산책 32분" · "14:47 ~ 15:19" · >
class _SegmentRow extends StatelessWidget {
  const _SegmentRow(this.seg);
  final StatusSegment seg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = seg.status;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _editSheet(context, seg),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        child: Row(
          children: [
            Icon(s.icon, color: s.color, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${s.label} ${durationText(seg.duration)}'),
                  if (seg.event.byAi)
                    TextSpan(text: '  AI', style: TextStyle(fontSize: 12, color: theme.colorScheme.primary)),
                ]),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              '${clockText(seg.start)} ~ ${seg.ongoing ? '지금' : clockText(seg.end)}',
              style: TextStyle(
                fontSize: 16,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: seg.ongoing ? s.color : null,
                fontWeight: seg.ongoing ? FontWeight.bold : null,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: theme.colorScheme.outline),
          ],
        ),
      ),
    );
  }
}

Future<void> _editSheet(BuildContext context, StatusSegment seg) async {
  final e = seg.event;
  final store = HomeStore.instance;
  final messenger = ScaffoldMessenger.of(context);
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(e.status.icon, color: e.status.color),
            title: Text('${e.status.label} · ${e.time.month}/${e.time.day} ${clockText(e.time)} 시작'),
            subtitle: Text(e.byAi ? 'AI가 판단' : '${e.byName}님이 기록'),
          ),
          ListTile(
            leading: const Icon(Icons.schedule_rounded),
            title: const Text('시작 시간 바꾸기'),
            onTap: () => Navigator.pop(ctx, 'time'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded),
            title: const Text('이 기록 지우기'),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (action == 'delete') {
    await store.deleteEvent(e);
  } else if (action == 'time') {
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(e.time));
    if (picked == null) return;
    final t = e.time;
    final err = await store.moveEvent(e, DateTime(t.year, t.month, t.day, picked.hour, picked.minute));
    if (err != null) messenger.showSnackBar(SnackBar(content: Text(err)));
  }
}

/// 홈 탭 맨 위 카드: "지금 산책 중 · 14:47부터 · 32분째". 가족·카메라 보는 사람 모두 같은 상태를 본다.
class StatusBanner extends StatefulWidget {
  const StatusBanner({super.key});

  @override
  State<StatusBanner> createState() => _StatusBannerState();
}

class _StatusBannerState extends State<StatusBanner> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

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
                        Text(
                          '${_sinceText(s.since)}부터 · ${durationText(DateTime.now().difference(s.since))}째'
                          ' · ${s.byAi ? 'AI' : s.byName}',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}

String _sinceText(DateTime t) {
  final now = DateTime.now();
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  return sameDay ? clockText(t) : '${t.month}/${t.day} ${clockText(t)}';
}
