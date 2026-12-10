import 'package:material_ui/material_ui.dart';

import '../ui/toss_design.dart';

/// 반려동물의 지금 상태. 버튼을 누르면 그 시각부터 이 상태가 시작되고, 다음 상태를 누를 때 끝난다.
/// 가족 모두에게 같은 상태가 보인다.
///
/// [manual]: 사람이 버튼으로 고르는 상태. 나머지(놀기·잠)는 나중에 AI가 카메라를 보고 정한다
/// (사람이 따로 안 누르고 집에 있을 때 고양이가 뭘 하는지는 사람이 체크할 수 없으니까).
enum PetStatus {
  walk('산책', '산책 중', Icons.directions_walk_rounded, Color(0xFF2EB875), TossGraphicKind.statusWalk),
  home('집', '집에 있어요', Icons.home_rounded, Color(0xFFF05650), TossGraphicKind.statusHome),
  bath('목욕', '목욕 중', Icons.bathtub_rounded, Color(0xFF3182F6), TossGraphicKind.statusBath),
  hospital('병원', '병원에 있어요', Icons.local_hospital_rounded, Color(0xFFF04452), TossGraphicKind.statusHospital),
  play('놀기', '집에서 노는 중', Icons.toys_rounded, Color(0xFFFF9F2E), TossGraphicKind.statusPlay, manual: false),
  sleep('잠', '자는 중', Icons.bedtime_rounded, Color(0xFF6B7CFF), TossGraphicKind.statusSleep, manual: false);

  const PetStatus(this.label, this.nowText, this.icon, this.color, this.graphic, {this.manual = true});
  final String label;
  final String nowText;
  final IconData icon;
  final Color color;
  final TossGraphicKind graphic;
  final bool manual;

  static List<PetStatus> get buttons => values.where((s) => s.manual).toList();

  static PetStatus? byName(String? name) => values.where((s) => s.name == name).firstOrNull;
}

/// 상태가 바뀐 순간 1건. 이 시각부터 다음 기록 시각까지가 그 상태였던 구간이다.
class PetEvent {
  const PetEvent({required this.status, required this.by, required this.byName, required this.at, this.src});

  final PetStatus status;
  final String by; // 기록한 사람 uid
  final String byName;
  final int at; // 밀리초

  /// 'ai'면 AI가 정한 상태. null이면 사람이 누른 것.
  final String? src;

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(at);
  bool get byAi => src == 'ai';

  PetEvent copyWith({int? at}) => PetEvent(status: status, by: by, byName: byName, at: at ?? this.at, src: src);

  Map<String, Object> toMap() => {'k': status.name, 'by': by, 'n': byName, 'at': at, 'src': ?src};

  static PetEvent? fromMap(Object? o) {
    if (o is! Map) return null;
    final s = PetStatus.byName(o['k'] as String?);
    final at = o['at'];
    if (s == null || at is! int) return null;
    return PetEvent(
      status: s,
      by: (o['by'] as String?) ?? '',
      byName: (o['n'] as String?) ?? '',
      at: at,
      src: o['src'] as String?,
    );
  }
}

/// 지금 상태 + 누가 언제 시작했는지.
class CurrentStatus {
  const CurrentStatus(this.status, this.byName, this.at, {this.byAi = false});

  final PetStatus status;
  final String byName;
  final int at;
  final bool byAi;

  DateTime get since => DateTime.fromMillisecondsSinceEpoch(at);

  static CurrentStatus? fromMap(Object? o) {
    final e = PetEvent.fromMap(o);
    return e == null ? null : CurrentStatus(e.status, e.byName, e.at, byAi: e.byAi);
  }
}

/// 타임라인 한 줄: [start]부터 [end]까지 [status]. end가 null이면 지금도 이어지는 중.
/// 하루 화면에서는 그날 0시~24시로 잘라서 보여준다 (자정을 넘긴 구간).
class StatusSegment {
  const StatusSegment(this.event, this.start, this.end, {required this.ongoing});

  final PetEvent event;
  final DateTime start;
  final DateTime end;
  final bool ongoing;

  PetStatus get status => event.status;
  Duration get duration => end.difference(start);
}

/// 카톡 링크로 들어오겠다는 요청 (주인이 수락·거절).
class JoinRequest {
  const JoinRequest(this.uid, this.name, this.code, this.at);

  final String uid;
  final String name;
  final String code;
  final int at;
}

/// 가족 구성원.
class HomeMember {
  const HomeMember(this.uid, this.name, {required this.isOwner});

  final String uid;
  final String name;
  final bool isOwner;
}

/// PC 바탕화면 뷰어 기기 (읽기 전용 연결, 가족 정원에 포함되지 않는다).
class PcViewerInfo {
  const PcViewerInfo(this.uid, this.name, this.at);

  final String uid;
  final String name;
  final int at;
}

// ---------------- 시간 글자 ----------------

String clockText(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// "1시간 5분", "32분", "1분 미만".
String durationText(Duration d) {
  final m = d.inMinutes;
  if (m < 1) return '1분 미만';
  final h = m ~/ 60, r = m % 60;
  if (h == 0) return '$r분';
  return r == 0 ? '$h시간' : '$h시간 $r분';
}

const weekdayNames = ['월', '화', '수', '목', '금', '토', '일'];

String dateTitle(DateTime d) => '${d.month}월 ${d.day}일 ${weekdayNames[d.weekday - 1]}요일';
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
