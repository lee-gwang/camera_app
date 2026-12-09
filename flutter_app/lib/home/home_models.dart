import 'package:material_ui/material_ui.dart';

/// 반려동물의 지금 상태 (기록 탭에서 고른다). 가족 모두에게 같은 상태가 보인다.
enum PetStatus {
  walk('산책', '산책 중', Icons.directions_walk_rounded, Color(0xFF3BA55C)),
  home('집', '집에 있어요', Icons.home_rounded, Color(0xFFF4A259)),
  bath('목욕', '목욕 중', Icons.bathtub_rounded, Color(0xFF3D8BFD)),
  hospital('병원', '병원 가는 중', Icons.local_hospital_rounded, Color(0xFFE5484D));

  const PetStatus(this.label, this.nowText, this.icon, this.color);
  final String label;
  final String nowText;
  final IconData icon;
  final Color color;

  static PetStatus? byName(String? name) => values.where((s) => s.name == name).firstOrNull;
}

/// 기록 1건 (상태를 고를 때마다 하나씩 쌓인다).
class PetEvent {
  const PetEvent({required this.status, required this.by, required this.byName, required this.at});

  final PetStatus status;
  final String by; // 기록한 사람 uid
  final String byName;
  final int at; // 밀리초

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(at);

  Map<String, Object> toMap() => {'k': status.name, 'by': by, 'n': byName, 'at': at};

  static PetEvent? fromMap(Object? o) {
    if (o is! Map) return null;
    final s = PetStatus.byName(o['k'] as String?);
    final at = o['at'];
    if (s == null || at is! int) return null;
    return PetEvent(status: s, by: (o['by'] as String?) ?? '', byName: (o['n'] as String?) ?? '', at: at);
  }
}

/// 지금 상태 + 누가 언제 바꿨는지.
class CurrentStatus {
  const CurrentStatus(this.status, this.byName, this.at);

  final PetStatus status;
  final String byName;
  final int at;

  static CurrentStatus? fromMap(Object? o) {
    final e = PetEvent.fromMap(o);
    return e == null ? null : CurrentStatus(e.status, e.byName, e.at);
  }
}

/// 가족 구성원.
class HomeMember {
  const HomeMember(this.uid, this.name, {required this.isOwner});

  final String uid;
  final String name;
  final bool isOwner;
}

// ---------------- 달성 (뱃지) ----------------

/// 메달 등급: 색·테두리 모양이 달라진다.
enum MedalTier { bronze, silver, gold, platinum }

/// 달성 조건.
/// - daily: 하루에 [status]를 [goal]번 → 그날 달성 (매일 다시 받을 수 있음)
/// - total: 지금까지 [status] 합계 [goal]번 (status가 null이면 모든 기록)
/// - streak: [goal]일 연속 하루 1번 이상 (status가 null이면 아무 기록)
/// - family: 하루에 가족 [goal]명 이상이 기록 → 그날 달성
enum AchievementType { daily, total, streak, family }

class AchievementDef {
  const AchievementDef(this.id, this.title, this.icon, this.tier, this.type, {this.status, this.goal = 1});

  final String id;
  final String title;
  final IconData icon;
  final MedalTier tier;
  final AchievementType type;
  final PetStatus? status;
  final int goal;

  bool get repeatable => type == AchievementType.daily || type == AchievementType.family;

  String get description {
    final what = status?.label ?? '기록';
    return switch (type) {
      AchievementType.daily => '하루에 $what $goal번',
      AchievementType.total => '$what 누적 $goal번',
      AchievementType.streak => '$goal일 연속 $what',
      AchievementType.family => '하루에 가족 $goal명이 기록',
    };
  }
}

const achievementDefs = <AchievementDef>[
  AchievementDef('first_record', '첫 기록', Icons.flag_rounded, MedalTier.bronze, AchievementType.total),
  AchievementDef('daily_walk_1', '오늘도 산책', Icons.directions_walk_rounded, MedalTier.bronze, AchievementType.daily,
      status: PetStatus.walk),
  AchievementDef('daily_walk_2', '하루 두 번 산책', Icons.directions_run_rounded, MedalTier.silver, AchievementType.daily,
      status: PetStatus.walk, goal: 2),
  AchievementDef('streak_walk_3', '3일 연속 산책', Icons.local_fire_department_rounded, MedalTier.silver,
      AchievementType.streak,
      status: PetStatus.walk, goal: 3),
  AchievementDef('streak_walk_7', '7일 연속 산책', Icons.whatshot_rounded, MedalTier.gold, AchievementType.streak,
      status: PetStatus.walk, goal: 7),
  AchievementDef('total_walk_10', '산책 10회', Icons.pets_rounded, MedalTier.silver, AchievementType.total,
      status: PetStatus.walk, goal: 10),
  AchievementDef('total_walk_50', '산책 마스터', Icons.hiking_rounded, MedalTier.gold, AchievementType.total,
      status: PetStatus.walk, goal: 50),
  AchievementDef('total_home_20', '무사 귀가 20회', Icons.home_rounded, MedalTier.silver, AchievementType.total,
      status: PetStatus.home, goal: 20),
  AchievementDef('total_bath_5', '뽀송뽀송', Icons.water_drop_rounded, MedalTier.silver, AchievementType.total,
      status: PetStatus.bath, goal: 5),
  AchievementDef('first_hospital', '용감한 첫 진료', Icons.healing_rounded, MedalTier.bronze, AchievementType.total,
      status: PetStatus.hospital),
  AchievementDef('total_hospital_5', '건강 지킴이', Icons.health_and_safety_rounded, MedalTier.gold,
      AchievementType.total,
      status: PetStatus.hospital, goal: 5),
  AchievementDef('family_day', '함께 돌봄', Icons.groups_rounded, MedalTier.gold, AchievementType.family, goal: 2),
  AchievementDef('streak_any_7', '7일 연속 기록', Icons.emoji_events_rounded, MedalTier.gold, AchievementType.streak,
      goal: 7),
  AchievementDef('streak_any_30', '한 달 개근', Icons.workspace_premium_rounded, MedalTier.platinum,
      AchievementType.streak,
      goal: 30),
];
