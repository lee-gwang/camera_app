import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../native/native_bridge.dart';
import '../pairing/pair_info.dart';
import '../pairing/pairing_store.dart';
import '../rtc/cloud_signaling.dart';
import '../usage/usage_log.dart';
import 'home_models.dart';

/// 집(가족 묶음). 보는 사람(주인) 한 명이 만들고, 가족은 주인의 초대 QR로 들어온다.
/// 카메라·지금 상태·시간대별 기록은 집에 붙어 있어서 가족 모두에게 같이 보인다.
/// 카메라 폰이 바뀌어도 주인이 새 카메라를 연동하면 가족에게 자동으로 보인다.
///
/// Firestore (규칙: firestore.rules)
/// - `homes/{homeId}`: owner, members[uid], names{uid: 별명}, cameras[연동 QR 문자열],
///   status{k,by,n,at,src?} (지금 상태와 시작 시각), joinCode
/// - `homes/{homeId}/invites/{code}`: expiresAt — 초대 QR (10분 유효)
/// - `homes/{homeId}/days/{yyyy-MM-dd}`: events[{k,by,n,at,src?}] — 상태가 바뀐 순간들. 한 기록부터 다음 기록까지가 그 상태였던 구간.
///
/// 사람 구분은 Firebase 익명 로그인 uid (앱을 지우면 새 사람이 된다 — 나중에 계정 로그인으로 바꿀 예정).
class HomeStore extends ChangeNotifier {
  HomeStore._();
  static final instance = HomeStore._();

  /// 집 한 곳에 들어올 수 있는 사람 수 (카메라 1대를 볼 수 있는 사람 수와 같다).
  static const maxMembers = PairingStore.maxViewers;
  static const inviteValid = Duration(minutes: 10);

  /// 읽어 오는 기록 날 수 (기록 화면에서 이전 날짜로 넘겨 볼 수 있는 범위).
  static const historyDays = 40;

  static const _kHomeId = 'home_id';

  final _pairing = PairingStore.instance;
  final _db = FirebaseFirestore.instance;
  SharedPreferences? _p;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _homeSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _daysSub;

  String? homeId;
  String? uid;
  String ownerUid = '';
  List<HomeMember> members = const [];
  CurrentStatus? status;

  /// 날짜 → 그날 기록 (최근 [historyDays]일).
  Map<String, List<PetEvent>> days = const {};

  /// 집 기능을 쓸 수 있는지 (Firebase 연결 + 로그인 + 집 문서 읽음).
  bool ready = false;
  String? error;

  bool get isOwner => uid != null && uid == ownerUid;
  bool get available => CloudSignaling.isAvailable;

  DocumentReference<Map<String, dynamic>> get _home => _db.collection('homes').doc(homeId);

  // ---------------- 시작 ----------------

  /// 앱 시작 시(보는 폰). 집이 없으면 내가 주인인 집을 만든다.
  Future<void> start() async {
    if (!available) return;
    _p ??= await SharedPreferences.getInstance();
    await UsageLog.ensureSignedIn();
    uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      error = '로그인에 실패했어요. 인터넷 연결을 확인해 주세요.';
      notifyListeners();
      return;
    }
    homeId = _p!.getString(_kHomeId);
    if (homeId == null) await _createOwnHome();
    _listen();
    _pairing.removeListener(_onPairingChanged);
    _pairing.addListener(_onPairingChanged);
  }

  Future<void> _createOwnHome() async {
    final id = _newId(32);
    await _db.collection('homes').doc(id).set({
      'owner': uid,
      'members': [uid],
      'names': {uid!: _pairing.myName},
      // 지금 이 폰에 연동돼 있던 카메라를 그대로 집 카메라로 가져간다.
      'cameras': [for (final c in _pairing.cameras) c.info.toUri()],
      'createdAt': FieldValue.serverTimestamp(),
    });
    homeId = id;
    await _p!.setString(_kHomeId, id);
  }

  void _listen() {
    _homeSub?.cancel();
    _daysSub?.cancel();
    _homeSub = _home.snapshots().listen(_onHome, onError: _onHomeError);
    final from = dayKey(DateTime.now().subtract(const Duration(days: historyDays)));
    _daysSub = _home
        .collection('days')
        .where(FieldPath.documentId, isGreaterThanOrEqualTo: from)
        .snapshots()
        .listen(_onDays, onError: (Object e) => debugPrint('HomeStore days listen failed: $e'));
  }

  void _onHome(DocumentSnapshot<Map<String, dynamic>> snap) {
    final d = snap.data();
    if (d == null) {
      _lostHome();
      return;
    }
    ownerUid = d['owner'] as String? ?? '';
    final names = Map<String, dynamic>.from(d['names'] as Map? ?? {});
    final ids = List<String>.from(d['members'] as List? ?? const []);
    members = [
      for (final id in ids) HomeMember(id, (names[id] as String?) ?? PairingStore.defaultViewerName, isOwner: id == ownerUid),
    ];
    status = CurrentStatus.fromMap(d['status']);
    _pushNativeStatus();
    final cams = List<String>.from(d['cameras'] as List? ?? const []);
    _homeCameras = cams;
    if (isOwner) {
      // 주인: 이 폰의 카메라 목록이 기준. 집 문서와 다르면 올린다.
      _pushCameras();
    } else {
      // 가족: 집 카메라를 그대로 받아 온다 (카메라 폰이 바뀌어도 자동 반영).
      _pairing.replaceCameras([for (final u in cams) ?PairInfo.parse(u)]);
    }
    if (names[uid] != _pairing.myName) _home.update({'names.$uid': _pairing.myName}).ignore();
    ready = true;
    error = null;
    notifyListeners();
  }

  void _onHomeError(Object e) {
    debugPrint('HomeStore home listen failed: $e');
    // 주인이 나를 내보냈거나 집이 없어짐 → 내 집을 새로 만든다.
    if (e is FirebaseException && e.code == 'permission-denied') {
      _lostHome();
      return;
    }
    error = '가족 정보를 못 불러왔어요 ($e)';
    notifyListeners();
  }

  Future<void> _lostHome() async {
    if (!isOwner) _pairing.replaceCameras(const []);
    await _resetToOwnHome();
  }

  Future<void> _resetToOwnHome() async {
    _homeSub?.cancel();
    _daysSub?.cancel();
    ready = false;
    ownerUid = '';
    members = const [];
    status = null;
    days = const {};
    _pushNativeStatus();
    notifyListeners();
    await _p?.remove(_kHomeId);
    homeId = null;
    await _createOwnHome();
    _listen();
  }

  void _onDays(QuerySnapshot<Map<String, dynamic>> q) {
    days = {
      for (final doc in q.docs)
        doc.id: [for (final o in doc.data()['events'] as List? ?? const []) ?PetEvent.fromMap(o)]
          ..sort((a, b) => a.at.compareTo(b.at)),
    };
    notifyListeners();
  }

  // ---------------- 카메라 ----------------

  List<String> _localCameraUris() => [for (final c in _pairing.cameras) c.info.toUri()];

  void _onPairingChanged() {
    if (!ready || homeId == null) return;
    if (isOwner) _pushCameras();
    // 내 별명이 바뀌었으면 집에도 반영 (가족 화면·기록에 보이는 이름).
    final mine = members.where((m) => m.uid == uid).firstOrNull;
    if (mine != null && mine.name != _pairing.myName) {
      _home.update({'names.$uid': _pairing.myName}).ignore();
    }
  }

  List<String> _homeCameras = const [];

  void _pushCameras() {
    final local = _localCameraUris();
    if (listEquals(local, _homeCameras)) return;
    _homeCameras = local;
    _home.update({'cameras': local}).catchError((Object e) => debugPrint('push cameras failed: $e'));
  }

  // ---------------- 가족 ----------------

  /// 주인: 초대 QR에 넣을 링크. 10분 동안만 쓸 수 있다.
  Future<String> createInvite() async {
    final code = _newId(24);
    await _home.collection('invites').doc(code).set({
      'expiresAt': Timestamp.fromDate(DateTime.now().add(inviteValid)),
      'by': uid,
    });
    return Uri(scheme: 'catcam', host: 'join', queryParameters: {'home': homeId, 'code': code}).toString();
  }

  /// 초대 링크인지 (catcam://join?home=..&code=..). 맞으면 (homeId, code).
  static (String, String)? parseInvite(String? text) {
    final uri = Uri.tryParse(text?.trim() ?? '');
    if (uri == null || uri.scheme != 'catcam' || uri.host != 'join') return null;
    final h = uri.queryParameters['home'] ?? '', c = uri.queryParameters['code'] ?? '';
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(h) || !RegExp(r'^[0-9a-f]{24}$').hasMatch(c)) return null;
    return (h, c);
  }

  /// 가족: 초대 QR로 주인의 집에 들어간다. 실패하면 사람이 읽을 문구.
  Future<String?> join(String targetHome, String code) async {
    if (!available || uid == null) return '인터넷에 연결된 뒤 다시 해 주세요';
    if (targetHome == homeId) return '이미 이 가족이에요';
    final ref = _db.collection('homes').doc(targetHome);
    try {
      await ref.update({
        'members': FieldValue.arrayUnion([uid]),
        'names.$uid': _pairing.myName,
        'joinCode': code,
      });
    } on FirebaseException catch (e) {
      debugPrint('join failed: $e');
      return e.code == 'permission-denied'
          ? '초대 QR이 만료됐거나 가족이 다 찼어요 ($maxMembers명까지). 주인에게 새 초대 QR을 받아 주세요.'
          : '가족에 들어가지 못했어요 (${e.code})';
    }
    // 예전 내 집은 그대로 두고 (나 혼자였으면 버려진다) 새 집으로 옮긴다.
    _homeSub?.cancel();
    _daysSub?.cancel();
    homeId = targetHome;
    ready = false;
    await _p?.setString(_kHomeId, targetHome);
    _listen();
    notifyListeners();
    return null;
  }

  /// 가족: 이 집에서 나간다 → 내 집이 새로 생긴다 (카메라는 비워짐).
  Future<void> leave() async {
    if (isOwner || homeId == null) return;
    await _home.update({'members': FieldValue.arrayRemove([uid])}).catchError((Object e) {
      debugPrint('leave failed: $e');
    });
    _pairing.replaceCameras(const []);
    await _resetToOwnHome();
  }

  /// 주인: 가족 내보내기. (그 사람 폰에 남은 카메라 키까지 확실히 막으려면 카메라 폰에서 '새 QR')
  Future<void> removeMember(String memberUid) async {
    if (!isOwner || memberUid == uid) return;
    await _home.update({'members': FieldValue.arrayRemove([memberUid])});
  }

  // ---------------- 기록 ----------------

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String get today => dayKey(DateTime.now());

  List<PetEvent> eventsOn(String day) => days[day] ?? const [];

  /// 읽어 온 모든 기록 (시간순).
  List<PetEvent> get _allEvents => [for (final k in days.keys.toList()..sort()) ...eventsOn(k)];

  /// [day] 하루의 타임라인 (0시~24시로 자름, 시간순). 전날부터 이어진 상태는 0시부터 시작한다.
  List<StatusSegment> segmentsOn(DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = DateTime(day.year, day.month, day.day + 1);
    final now = DateTime.now();
    final all = _allEvents;
    final out = <StatusSegment>[];
    for (var i = 0; i < all.length; i++) {
      final e = all[i];
      final last = i == all.length - 1;
      final start = e.time;
      final end = last ? now : all[i + 1].time;
      if (!end.isAfter(dayStart) || !start.isBefore(dayEnd)) continue;
      out.add(StatusSegment(
        e,
        start.isBefore(dayStart) ? dayStart : start,
        end.isAfter(dayEnd) ? dayEnd : end,
        ongoing: last && now.isBefore(dayEnd),
      ));
    }
    return out;
  }

  /// [day] 하루 동안 상태별 합계 시간.
  Map<PetStatus, Duration> totalsOn(DateTime day) {
    final m = <PetStatus, Duration>{};
    for (final s in segmentsOn(day)) {
      m[s.status] = (m[s.status] ?? Duration.zero) + s.duration;
    }
    return m;
  }

  /// 지금부터 [s] 상태 시작 (이전 상태는 지금 끝난다). 이미 그 상태면 아무것도 안 한다.
  Future<void> setStatus(PetStatus s) async {
    if (!ready || uid == null || status?.status == s) return;
    final e = PetEvent(status: s, by: uid!, byName: _pairing.myName, at: DateTime.now().millisecondsSinceEpoch);
    final day = today;

    // 화면에 바로 보이게 먼저 반영 (스냅샷이 오면 서버 값으로 바뀐다).
    days = {...days, day: [...eventsOn(day), e]};
    status = CurrentStatus(s, e.byName, e.at);
    _pushNativeStatus();
    notifyListeners();

    final batch = _db.batch()
      ..set(_home.collection('days').doc(day), {
        'events': FieldValue.arrayUnion([e.toMap()]),
      }, SetOptions(merge: true))
      ..update(_home, {'status': e.toMap()});
    await batch.commit().catchError((Object err) => debugPrint('setStatus failed: $err'));
  }

  /// 잘못 누른 기록 지우기. 지금 상태를 지웠으면 그 전 상태로 돌아간다.
  Future<void> deleteEvent(PetEvent e) async {
    final day = dayKey(e.time);
    final all = _allEvents;
    final idx = all.indexWhere((x) => x.at == e.at && x.by == e.by);
    final wasCurrent = idx >= 0 && idx == all.length - 1;
    final prev = idx > 0 ? all[idx - 1] : null;
    days = {...days, day: eventsOn(day).where((x) => x.at != e.at || x.by != e.by).toList()};
    if (wasCurrent) {
      status = prev == null ? null : CurrentStatus(prev.status, prev.byName, prev.at, byAi: prev.byAi);
      _pushNativeStatus();
    }
    notifyListeners();
    final batch = _db.batch()
      ..update(_home.collection('days').doc(day), {
        'events': FieldValue.arrayRemove([e.toMap()]),
      });
    if (wasCurrent) batch.update(_home, {'status': prev?.toMap() ?? FieldValue.delete()});
    await batch.commit().catchError((Object err) => debugPrint('deleteEvent failed: $err'));
  }

  /// 시작 시각 고치기 (같은 날 안에서, 앞뒤 기록 사이로만). 못 바꾸면 사람이 읽을 문구.
  Future<String?> moveEvent(PetEvent e, DateTime newStart) async {
    final all = _allEvents;
    final idx = all.indexWhere((x) => x.at == e.at && x.by == e.by);
    if (idx < 0) return '기록을 찾지 못했어요';
    final prev = idx > 0 ? all[idx - 1].time : null;
    final next = idx < all.length - 1 ? all[idx + 1].time : DateTime.now();
    if (dayKey(newStart) != dayKey(e.time)) return '같은 날 안에서만 바꿀 수 있어요';
    if (prev != null && !newStart.isAfter(prev)) return '앞 기록(${clockText(prev)})보다 뒤여야 해요';
    if (!newStart.isBefore(next)) return '${idx == all.length - 1 ? '지금' : '다음 기록(${clockText(next)})'}보다 앞이어야 해요';

    final moved = e.copyWith(at: newStart.millisecondsSinceEpoch);
    final day = dayKey(e.time);
    final isCurrent = idx == all.length - 1;
    days = {
      ...days,
      day: [for (final x in eventsOn(day)) (x.at == e.at && x.by == e.by) ? moved : x]..sort((a, b) => a.at.compareTo(b.at)),
    };
    if (isCurrent) {
      status = CurrentStatus(moved.status, moved.byName, moved.at, byAi: moved.byAi);
      _pushNativeStatus();
    }
    notifyListeners();
    final ref = _home.collection('days').doc(day);
    // arrayRemove와 arrayUnion은 한 번에 같은 필드에 못 써서 두 번 나눈다.
    final batch = _db.batch()
      ..update(ref, {'events': FieldValue.arrayRemove([e.toMap()])})
      ..update(ref, {'events': FieldValue.arrayUnion([moved.toMap()])});
    if (isCurrent) batch.update(_home, {'status': moved.toMap()});
    await batch.commit().catchError((Object err) => debugPrint('moveEvent failed: $err'));
    return null;
  }

  CurrentStatus? _nativeSent;

  /// 폰 위젯(안드로이드 홈 화면 위젯, iOS 잠금화면 Live Activity)에도 지금 상태를 보낸다.
  void _pushNativeStatus() {
    final s = status, sent = _nativeSent;
    if (s == null && sent == null) return;
    if (s != null && sent != null && s.status == sent.status && s.at == sent.at) return;
    _nativeSent = s;
    NativeBridge.setPetStatus(s == null ? null : (s.status.nowText, s.at, s.byName));
  }

  static String _newId(int hexLen) {
    final r = Random.secure();
    return List.generate(hexLen ~/ 2, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
