import 'package:material_ui/material_ui.dart';

/// 반려동물의 지금 상태. 버튼을 누르면 그 시각부터 이 상태가 시작되고, 다음 상태를 누를 때 끝난다.
/// 가족 모두에게 같은 상태가 보인다.
///
/// [manual]: 사람이 버튼으로 고르는 상태. 나머지(놀기·잠)는 나중에 AI가 카메라를 보고 정한다
/// (사람이 따로 안 누르고 집에 있을 때 고양이가 뭘 하는지는 사람이 체크할 수 없으니까).
enum PetStatus {
  walk('산책', '산책 중', Icons.directions_walk_rounded, Color(0xFF3BA55C)),
  hospital('병원', '병원에 있어요', Icons.local_hospital_rounded, Color(0xFFE5484D)),
  bath('목욕', '목욕 중', Icons.bathtub_rounded, Color(0xFF3D8BFD)),
  home('집', '집에 있어요', Icons.home_rounded, Color(0xFFF4A259)),
  play('놀기', '집에서 노는 중', Icons.toys_rounded, Color(0xFFE6A700), manual: false),
  sleep('잠', '자는 중', Icons.bedtime_rounded, Color(0xFF7C6CF2), manual: false);

  const PetStatus(this.label, this.nowText, this.icon, this.color, {this.manual = true});
  final String label;
  final String nowText;
  final IconData icon;
  final Color color;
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

/// 가족 구성원.
class HomeMember {
  const HomeMember(this.uid, this.name, {required this.isOwner});

  final String uid;
  final String name;
  final bool isOwner;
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
