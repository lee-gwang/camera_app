import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../home/home_models.dart';
import '../home/home_store.dart';
import '../pairing/pairing_store.dart';
import 'cat_scene.dart';
import 'toss_design.dart';

/// 기록 탭: 참고 화면(Toss / Flex 근무 기록) 레이아웃과 색감 그대로,
/// 버튼을 누르면 "지금부터" 그 상태가 시작되고 아래에 하루 타임라인이 깔끔하게 쌓인다.
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  final store = HomeStore.instance;
  late DateTime _day = _today();
  Timer? _tick;
  bool _wasToday = true;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _isToday => _day == _today();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() {
        if (_wasToday && !_isToday) _day = _today();
      });
    });
  }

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
    final pairing = PairingStore.instance;
    return Scaffold(
      backgroundColor: TossColors.white,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([store, pairing]),
          builder: (context, _) {
            if (!store.ready) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    store.error ?? (store.available ? '가족 정보를 불러오는 중…' : '인터넷에 연결돼야 기록할 수 있어요'),
                    style: TextStyle(color: store.error != null ? theme.colorScheme.error : TossColors.ink500),
                  ),
                ),
              );
            }
            final segs = store.segmentsOn(_day);
            final totals = store.totalsOn(_day);
            final aiOn = pairing.aiEnabled;
            return ListView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              children: [
                // 상단 날짜 줄 (참고 PNG의 "12월 9일 수요일" 위치·톤)
                Row(
                  children: [
                    Text(
                      dateTitle(_day),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: TossColors.ink500,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const Spacer(),
                    if (!_isToday)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(99),
                          onTap: () => setState(() {
                            _day = _today();
                            _wasToday = true;
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: TossColors.blueSoft,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Text(
                              '오늘',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: TossColors.blueText),
                            ),
                          ),
                        ),
                      ),
                    _DayNavButton(icon: Icons.chevron_left_rounded, onTap: () => _moveDay(-1)),
                    const SizedBox(width: 4),
                    _DayNavButton(icon: Icons.chevron_right_rounded, onTap: _isToday ? null : () => _moveDay(1)),
                  ],
                ),
                const SizedBox(height: 8),
                _Headline(isToday: _isToday, totals: totals),
                if (_isToday) ...[
                  const SizedBox(height: 18),
                  _AiModeBanner(
                    aiEnabled: aiOn,
                    onToggle: () => pairing.setAiEnabled(!aiOn),
                  ),
                  const SizedBox(height: 12),
                  if (aiOn)
                    Row(
                      children: [
                        for (final (i, s) in PetStatus.buttons.indexed) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(child: _StatusTile(s)),
                        ],
                      ],
                    )
                  else ...[
                    Row(
                      children: [
                        Expanded(child: _StatusTile(PetStatus.sleep)),
                        const SizedBox(width: 10),
                        Expanded(child: _StatusTile(PetStatus.play)),
                        const SizedBox(width: 10),
                        Expanded(child: _StatusTile(PetStatus.home)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: _StatusTile(PetStatus.walk)),
                        const SizedBox(width: 10),
                        Expanded(child: _StatusTile(PetStatus.bath)),
                        const SizedBox(width: 10),
                        Expanded(child: _StatusTile(PetStatus.hospital)),
                      ],
                    ),
                  ],
                ],
                const SizedBox(height: 24),
                const Divider(height: 1, color: TossColors.divider),
                const SizedBox(height: 8),
                if (segs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        const TossGraphic(TossGraphicKind.statusSleep, size: 42),
                        const SizedBox(height: 10),
                        Text(
                          _isToday ? '위 버튼을 누르면 지금부터 기록이 시작돼요' : '이날은 남긴 기록이 없어요',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: TossColors.ink500, fontSize: 14),
                        ),
                      ],
                    ),
                  )
                else
                  for (final s in segs) _SegmentRow(s),
                if (segs.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    '기록을 누르면 시작 시각을 고치거나 지울 수 있어요',
                    style: TextStyle(fontSize: 12.5, color: TossColors.ink500),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DayNavButton extends StatelessWidget {
  const _DayNavButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: TossColors.tileGray,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, size: 20, color: onTap == null ? TossColors.ink300 : TossColors.ink700),
          ),
        ),
      );
}

/// 큰 상태 헤드라인 + 그날 상태별 합계 알약.
class _Headline extends StatelessWidget {
  const _Headline({required this.isToday, required this.totals});

  final bool isToday;
  final Map<PetStatus, Duration> totals;

  @override
  Widget build(BuildContext context) {
    final s = HomeStore.instance.status;
    final shown = [for (final p in PetStatus.values) if ((totals[p] ?? Duration.zero) > Duration.zero) p];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isToday
              ? (s == null
                  ? '아직 오늘 상태를 고르지 않았어요'
                  : '지금 ${s.status.nowText} · ${durationText(DateTime.now().difference(s.since))}째')
              : '이날의 돌봄 기록',
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: TossColors.ink900,
            letterSpacing: -0.5,
            height: 1.3,
          ),
        ),
        if (isToday && s != null) ...[
          const SizedBox(height: 5),
          Text(
            '${clockText(s.since)}부터 · ${s.byAi ? 'AI 자동 기록' : '${s.byName}님이 시작'}',
            style: const TextStyle(fontSize: 13.5, color: TossColors.ink500),
          ),
        ],
        if (shown.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in shown)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: TossColors.tileGray,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TossGraphic(p.graphic, size: 17),
                      const SizedBox(width: 6),
                      Text(
                        '${p.label} ${durationText(totals[p]!)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: TossColors.ink700,
                        ),
                      ),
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

/// 참고 PNG의 '사무실 / 재택 / 오재점출 / 외근' 4칸 스쿼클 타일 그대로:
/// 비선택은 연회색(#F2F4F6), 선택은 연블루(#EDF5FF) + 토스 블루(#3182F6) 테두리.
class _StatusTile extends StatelessWidget {
  const _StatusTile(this.s);
  final PetStatus s;

  @override
  Widget build(BuildContext context) {
    final store = HomeStore.instance;
    final current = store.status?.status == s;
    return Material(
      color: current ? TossColors.blueTile : TossColors.tileGray,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: current ? TossColors.blue : Colors.transparent, width: 1.8),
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
          padding: const EdgeInsets.symmetric(vertical: 17),
          child: Column(
            children: [
              TossGraphic(s.graphic, size: 34),
              const SizedBox(height: 8),
              Text(
                s.label,
                style: TextStyle(
                  fontWeight: current ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 14.5,
                  color: current ? TossColors.ink900 : TossColors.ink700,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 타임라인 한 줄: Toss 멀티톤 아이콘 · "산책 32분" · "14:47 ~ 15:19" · >
class _SegmentRow extends StatelessWidget {
  const _SegmentRow(this.seg);
  final StatusSegment seg;

  @override
  Widget build(BuildContext context) {
    final s = seg.status;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _editSheet(context, seg),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 2),
        child: Row(
          children: [
            TossGraphic(s.graphic, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      '${s.label} ${durationText(seg.duration)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: TossColors.ink700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  if (seg.event.byAi) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: TossColors.blueSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'AI',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: TossColors.blueText),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Text(
              '${clockText(seg.start)} ~ ${seg.ongoing ? '지금' : clockText(seg.end)}',
              style: TextStyle(
                fontSize: 15.5,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: seg.ongoing ? TossColors.blue : TossColors.ink600,
                fontWeight: seg.ongoing ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: TossColors.ink300, size: 22),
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
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: TossGraphic(e.status.graphic, size: 34),
              title: Text(
                '${e.status.label} · ${e.time.month}/${e.time.day} ${clockText(e.time)} 시작',
                style: const TextStyle(fontWeight: FontWeight.w700, color: TossColors.ink900),
              ),
              subtitle: Text(
                e.byAi ? 'AI가 판단' : '${e.byName}님이 기록',
                style: const TextStyle(color: TossColors.ink500),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.schedule_rounded, color: TossColors.ink700),
              title: const Text('시작 시간 바꾸기', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.pop(ctx, 'time'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: TossColors.red),
              title: const Text('이 기록 지우기', style: TextStyle(color: TossColors.red, fontWeight: FontWeight.w600)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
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

/// 홈 탭 맨 위 상태 카드: 깔끔한 화이트 카드 + Toss 스타일 상태 일러스트 (누르면 기록 탭으로 이동).
class StatusBanner extends StatefulWidget {
  const StatusBanner({super.key, this.onTap});

  final VoidCallback? onTap;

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
          final animMode = s == null ? CatAnimMode.sleep : CatAnimMode.fromKey(s.status.name);
          return Material(
            color: TossColors.white,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 78,
                      height: 54,
                      decoration: BoxDecoration(
                        color: s == null ? TossColors.tileGray : TossColors.blueTile,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: AnimatedCatScene(mode: animMode, characterOnly: true),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s == null ? '아직 기록된 상태가 없어요' : '지금 ${s.status.nowText}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 17.5,
                              color: TossColors.ink900,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            s == null
                                ? '눌러서 산책·집·목욕·병원 기록을 시작해요'
                                : '${_sinceText(s.since)}부터 · ${durationText(DateTime.now().difference(s.since))}째'
                                    ' · ${s.byAi ? '자동 기록' : s.byName}',
                            style: const TextStyle(color: TossColors.ink500, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                    if (s != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: TossColors.blueSoft,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Text(
                          '진행 중',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: TossColors.blueText),
                        ),
                      )
                    else
                      const Icon(Icons.chevron_right_rounded, color: TossColors.ink300, size: 22),
                  ],
                ),
              ),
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

class _AiModeBanner extends StatelessWidget {
  const _AiModeBanner({required this.aiEnabled, required this.onToggle});

  final bool aiEnabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: aiEnabled ? TossColors.blueSoft : TossColors.tileGray,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            TossGraphic(
              aiEnabled ? TossGraphicKind.previewSpark : TossGraphicKind.statusSleep,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                aiEnabled
                    ? 'AI 켜짐 · 낮잠·놀이는 자동 인식, 산책·병원은 직접 선택'
                    : 'AI 꺼짐 · 잠·놀기·산책·병원을 직접 눌러 설정해요',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: aiEnabled ? TossColors.blueText : TossColors.ink700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  aiEnabled ? '끄기' : 'AI 켜기',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: TossColors.blue,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
