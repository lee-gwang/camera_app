import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 기록할 수 있는 활동 종류. 지금은 보는 폰에서 버튼으로 기록하고,
/// 나중에 카메라 감지가 붙으면 감지 결과에서 [ActivityStore.record]를 부르면 된다.
enum ActivityKind {
  zoomies('우다다', '🏃'),
  walk('산책', '🐾'),
  play('사냥놀이', '🪶'),
  meal('밥', '🍚');

  const ActivityKind(this.label, this.emoji);
  final String label;
  final String emoji;
}

/// 뱃지 조건 종류.
/// - daily: 하루에 [ActivityKind]를 [goal]번 → 그날 달성. 여러 날 달성하면 횟수가 쌓인다.
/// - total: 지금까지 합계 [goal]번 → 한 번 달성.
/// - streak: [goal]일 연속으로 하루 1번 이상 → 한 번 달성. kind가 null이면 아무 활동이나.
/// - allInDay: 하루에 모든 종류를 1번 이상 → 그날 달성.
enum BadgeType { daily, total, streak, allInDay }

class BadgeDef {
  const BadgeDef(this.id, this.emoji, this.title, this.type, {this.kind, this.goal = 1});

  final String id;
  final String emoji;
  final String title;
  final BadgeType type;
  final ActivityKind? kind;
  final int goal;

  bool get repeatable => type == BadgeType.daily || type == BadgeType.allInDay;

  String get description {
    final what = kind?.label ?? '활동';
    return switch (type) {
      BadgeType.daily => '하루에 $what $goal번',
      BadgeType.total => '$what 누적 $goal번',
      BadgeType.streak => '$goal일 연속 $what',
      BadgeType.allInDay => '하루에 모든 활동 1번씩',
    };
  }
}

const badgeDefs = <BadgeDef>[
  BadgeDef('daily_zoomies_3', '⚡', '우다다 3연타', BadgeType.daily, kind: ActivityKind.zoomies, goal: 3),
  BadgeDef('daily_walk_3', '🐾', '산책왕', BadgeType.daily, kind: ActivityKind.walk, goal: 3),
  BadgeDef('daily_play_5', '🪶', '사냥 본능', BadgeType.daily, kind: ActivityKind.play, goal: 5),
  BadgeDef('daily_meal_2', '🍚', '잘 먹는 날', BadgeType.daily, kind: ActivityKind.meal, goal: 2),
  BadgeDef('all_in_day', '🌈', '알찬 하루', BadgeType.allInDay),
  BadgeDef('first_record', '🐣', '첫 기록', BadgeType.total, goal: 1),
  BadgeDef('total_zoomies_50', '🚀', '우다다 50회', BadgeType.total, kind: ActivityKind.zoomies, goal: 50),
  BadgeDef('total_walk_30', '🗺️', '산책 30회', BadgeType.total, kind: ActivityKind.walk, goal: 30),
  BadgeDef('streak_walk_3', '🔥', '3일 연속 산책', BadgeType.streak, kind: ActivityKind.walk, goal: 3),
  BadgeDef('streak_any_7', '🏆', '7일 연속 기록', BadgeType.streak, goal: 7),
];

/// 활동 기록·뱃지 저장소 (이 기기에만 저장, SharedPreferences).
/// - `activity_days`: {"yyyy-MM-dd": {"zoomies": 2, ...}}
/// - `activity_badges`: {"badgeId": {"first": "yyyy-MM-dd", "days": ["yyyy-MM-dd", ...]}}
///   (한 번만 받는 뱃지는 days가 [first] 하나)
class ActivityStore extends ChangeNotifier {
  ActivityStore._();
  static final instance = ActivityStore._();

  static const _kDays = 'activity_days';
  static const _kBadges = 'activity_badges';

  SharedPreferences? _p;
  final Map<String, Map<ActivityKind, int>> _days = {};
  final Map<String, List<String>> _earned = {};

  Future<void> load() async {
    final p = _p = await SharedPreferences.getInstance();
    _days.clear();
    _earned.clear();
    try {
      final raw = jsonDecode(p.getString(_kDays) ?? '{}') as Map<String, dynamic>;
      raw.forEach((day, counts) {
        final m = <ActivityKind, int>{};
        (counts as Map<String, dynamic>).forEach((k, v) {
          final kind = ActivityKind.values.where((e) => e.name == k).firstOrNull;
          if (kind != null && v is int && v > 0) m[kind] = v;
        });
        if (m.isNotEmpty) _days[day] = m;
      });
      final b = jsonDecode(p.getString(_kBadges) ?? '{}') as Map<String, dynamic>;
      b.forEach((id, v) => _earned[id] = List<String>.from((v as Map<String, dynamic>)['days'] as List));
    } catch (e) {
      debugPrint('ActivityStore load failed: $e');
    }
    notifyListeners();
  }

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String get today => dayKey(DateTime.now());

  int count(ActivityKind kind, [String? day]) => _days[day ?? today]?[kind] ?? 0;

  int total(ActivityKind? kind) {
    var sum = 0;
    for (final m in _days.values) {
      sum += kind == null ? m.values.fold(0, (a, b) => a + b) : (m[kind] ?? 0);
    }
    return sum;
  }

  /// 오늘부터 거꾸로 하루 1번 이상 기록된 날이 이어진 일수. 오늘 기록이 없으면 어제부터 센다.
  int streak(ActivityKind? kind) {
    bool has(DateTime d) {
      final m = _days[dayKey(d)];
      if (m == null) return false;
      return kind == null ? m.isNotEmpty : (m[kind] ?? 0) > 0;
    }

    var d = DateTime.now();
    if (!has(d)) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (has(d)) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  /// 뱃지 진행도 (현재값, 목표). daily·allInDay는 오늘 기준.
  (int, int) progress(BadgeDef b) => switch (b.type) {
        BadgeType.daily => (count(b.kind!), b.goal),
        BadgeType.total => (total(b.kind), b.goal),
        BadgeType.streak => (streak(b.kind), b.goal),
        BadgeType.allInDay => (ActivityKind.values.where((k) => count(k) > 0).length, ActivityKind.values.length),
      };

  bool _met(BadgeDef b) {
    final (cur, goal) = progress(b);
    return cur >= goal;
  }

  /// 받은 날짜들 (처음 받은 날이 맨 앞).
  List<String> earnedDays(String id) => _earned[id] ?? const [];
  bool earned(String id) => _earned.containsKey(id);
  bool earnedToday(String id) => earnedDays(id).contains(today);
  int get earnedCount => _earned.length;

  /// 활동 1번 기록. 이번 기록으로 새로 받은 뱃지를 돌려준다.
  List<BadgeDef> record(ActivityKind kind) {
    final m = _days.putIfAbsent(today, () => {});
    m[kind] = (m[kind] ?? 0) + 1;
    final fresh = <BadgeDef>[];
    for (final b in badgeDefs) {
      if (!_met(b)) continue;
      final days = _earned[b.id];
      if (days == null) {
        _earned[b.id] = [today];
        fresh.add(b);
      } else if (b.repeatable && !days.contains(today)) {
        days.add(today);
        fresh.add(b);
      }
    }
    _save();
    return fresh;
  }

  /// 잘못 누른 오늘 기록 1번 취소. 받은 뱃지는 그대로 둔다.
  void undo(ActivityKind kind) {
    final m = _days[today];
    final c = m?[kind] ?? 0;
    if (m == null || c == 0) return;
    if (c == 1) {
      m.remove(kind);
      if (m.isEmpty) _days.remove(today);
    } else {
      m[kind] = c - 1;
    }
    _save();
  }

  void _save() {
    final p = _p;
    if (p != null) {
      p.setString(
        _kDays,
        jsonEncode(_days.map((d, m) => MapEntry(d, m.map((k, v) => MapEntry(k.name, v))))),
      );
      p.setString(
        _kBadges,
        jsonEncode(_earned.map((id, days) => MapEntry(id, {'first': days.first, 'days': days}))),
      );
    }
    notifyListeners();
  }
}
