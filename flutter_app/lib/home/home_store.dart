import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_config.dart';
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
///   status{k,by,n,at,src?} (지금 상태와 시작 시각), totals{상태: 누적}, badges{달성ID: {first, days[]}}, joinCode
/// - `homes/{homeId}/invites/{code}`: expiresAt, kind(qr|link) — 초대 QR·카톡 링크 (10분 유효)
/// - `homes/{homeId}/requests/{uid}`: name, code, at, state(wait|ok|no) — 카톡 링크로 들어가기 요청 (주인이 수락)
/// - `homes/{homeId}/days/{yyyy-MM-dd}`: events[{k,by,n,at,src?}] — 상태가 바뀐 순간들. 한 기록부터 다음 기록까지가 그 상태였던 구간.
///
/// 사람 구분은 Firebase 익명 로그인 uid (앱을 지우면 새 사람이 된다 — 나중에 계정 로그인으로 바꿀 예정).
class HomeStore extends ChangeNotifier {
  HomeStore._();
  static final instance = HomeStore._();

  /// 집 한 곳에 등록할 수 있는 총 기기 수 (가족 폰 + PC 합계, 카메라 1대 정원과 동일).
  static const maxRegisteredDevices = PairingStore.maxViewers;
  static const maxMembers = maxRegisteredDevices;
  static const inviteValid = Duration(minutes: 10);

  /// 읽어 오는 기록 날 수 (기록 화면에서 이전 날짜로 넘겨 볼 수 있는 범위).
  static const historyDays = 40;

  static const _kHomeId = 'home_id';
  static const _kPendingHome = 'pending_home';

  /// 카톡 링크 초대 주소 (Firebase Hosting, hosting/join/index.html). 앱이 깔려 있으면 앱이 바로 열린다.
  static const inviteHost = AppConfig.hostingHost;

  final _pairing = PairingStore.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  SharedPreferences? _p;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _homeSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _daysSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _reqSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _pendingSub;
  StreamSubscription<({bool detected, String mode, String cameraName, int atMs})?>? _aiSub;
  String? _aiSubCamId;
  Timer? _aiExpireTimer;
  bool _aiLiveDetected = false;
  String _aiLiveMode = 'walk';
  int _aiLiveAtMs = 0;
  String _aiLiveCameraName = '';

  /// 카메라에서 1회 전송한 행동 상태를 유지하는 시간 (일반 행동은 3분, 낮잠(sleep)은 깨어날 때까지 유지).
  static const _aiStateTtlMs = 3 * 60 * 1000;

  bool get aiLiveDetected =>
      _aiLiveDetected &&
      _aiLiveAtMs > 0 &&
      (_aiLiveMode == 'sleep' || DateTime.now().millisecondsSinceEpoch - _aiLiveAtMs < _aiStateTtlMs);
  String get aiLiveMode => aiLiveDetected ? _aiLiveMode : 'walk';
  String get aiLiveCameraName => _aiLiveCameraName;
  bool get aiDeveloperMode => AppConfig.showDevTools && _pairing.aiDeveloperMode;

  /// 현재 UI/위젯이 표시해야 하는 동작 키.
  /// 개발자 AI 모드가 켜져 있으면 실시간 AI 감지만 반영하고, 미감지 시 기본값 'walk'(산책)를 반환한다.
  String get effectiveAnimModeKey {
    if (aiDeveloperMode) return aiLiveMode;
    return status?.status.name ?? 'sleep';
  }

  /// 주인: 카톡 링크로 들어오겠다고 기다리는 사람들.
  List<JoinRequest> requests = const [];

  /// 가족: 내가 링크로 들어가기 요청을 보내고 주인 수락을 기다리는 집.
  String? pendingHome;

  String? homeId;
  String? uid;
  String ownerUid = '';
  List<HomeMember> members = const [];
  List<PcViewerInfo> pcViewers = const [];
  int get registeredDeviceCount => members.length + pcViewers.length;
  bool get hasDeviceSlot => registeredDeviceCount < maxRegisteredDevices;
  CurrentStatus? status;
  Map<String, int> totals = const {};
  Map<String, List<String>> badges = const {};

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
    final pending = _p!.getString(_kPendingHome);
    if (pending != null) _watchPending(pending);
    _pairing.removeListener(_onPairingChanged);
    _pairing.addListener(_onPairingChanged);
    _pairing.removeListener(_syncAiWatch);
    _pairing.addListener(_syncAiWatch);
  }

  /// 카메라 폰 / 역할 미지정 전환 시: 보는 폰 Firebase 감시·AI 감시를 모두 중지한다.
  void stop() {
    _pairing.removeListener(_onPairingChanged);
    _pairing.removeListener(_syncAiWatch);
    _homeSub?.cancel();
    _homeSub = null;
    _daysSub?.cancel();
    _daysSub = null;
    _reqSub?.cancel();
    _reqSub = null;
    _pendingSub?.cancel();
    _pendingSub = null;
    _stopAiWatch();
    ready = false;
    error = null;
    notifyListeners();
  }

  Future<void> _createOwnHome() async {
    final id = _newId(32);
    await _db.collection('homes').doc(id).set({
      'owner': uid,
      'members': [uid],
      'names': {uid!: _pairing.myName},
      // 지금 이 폰에 연동돼 있던 카메라를 그대로 집 카메라로 가져간다.
      'cameras': [for (final c in _pairing.cameras) c.info.toUri()],
      'totals': <String, int>{},
      'badges': <String, Object>{},
      'createdAt': FieldValue.serverTimestamp(),
    });
    homeId = id;
    await _p!.setString(_kHomeId, id);
  }

  void _listen() {
    _homeSub?.cancel();
    _daysSub?.cancel();
    _reqSub?.cancel();
    _reqSub = null;
    requests = const [];
    _homeSub = _home.snapshots().listen(_onHome, onError: _onHomeError);
    final from = dayKey(DateTime.now().subtract(const Duration(days: historyDays)));
    _daysSub = _home
        .collection('days')
        .where(FieldPath.documentId, isGreaterThanOrEqualTo: from)
        .snapshots()
        .listen(_onDays, onError: (Object e) => debugPrint('HomeStore days listen failed: $e'));
    _syncAiWatch();
  }

  void _stopAiWatch() {
    _aiSub?.cancel();
    _aiSub = null;
    _aiSubCamId = null;
    _aiExpireTimer?.cancel();
    _aiExpireTimer = null;
    if (_aiLiveDetected || _aiLiveAtMs != 0) {
      _aiLiveDetected = false;
      _aiLiveMode = 'walk';
      _aiLiveAtMs = 0;
      _aiLiveCameraName = '';
      unawaited(NativeBridge.updateAiDetection(detected: false, mode: 'walk'));
    }
  }

  void _syncAiWatch() {
    if (_pairing.role != DeviceRole.viewer) {
      _stopAiWatch();
      return;
    }
    final cam = _pairing.cameras.where((c) => c.id == _pairing.selectedId).firstOrNull ??
        _pairing.cameras.firstOrNull;
    if (cam == null) {
      _stopAiWatch();
      return;
    }
    if (_aiSubCamId == cam.id && _aiSub != null) return;
    _stopAiWatch();
    _aiSubCamId = cam.id;
    _aiExpireTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_aiLiveDetected &&
          _aiLiveMode != 'sleep' &&
          DateTime.now().millisecondsSinceEpoch - _aiLiveAtMs >= _aiStateTtlMs) {
        _aiLiveDetected = false;
        _aiLiveMode = 'walk';
        unawaited(NativeBridge.updateAiDetection(detected: false, mode: 'walk'));
        notifyListeners();
      }
    });
    _aiSub = CloudSignaling.watchAiState(cam.info).listen(
      (st) {
        if (st == null) {
          if (_aiLiveDetected) {
            _aiLiveDetected = false;
            _aiLiveMode = 'walk';
            _aiLiveAtMs = 0;
            unawaited(NativeBridge.updateAiDetection(detected: false, mode: 'walk'));
            notifyListeners();
          }
          return;
        }
        final fresh = st.detected &&
            st.atMs > 0 &&
            (st.mode == 'sleep' || DateTime.now().millisecondsSinceEpoch - st.atMs < _aiStateTtlMs);
        final nextMode = fresh ? st.mode : 'walk';
        final changed = _aiLiveDetected != fresh ||
            _aiLiveMode != nextMode ||
            _aiLiveCameraName != st.cameraName;
        _aiLiveDetected = fresh;
        _aiLiveMode = nextMode;
        _aiLiveAtMs = st.atMs;
        _aiLiveCameraName = st.cameraName;
        if (changed) {
          unawaited(NativeBridge.updateAiDetection(detected: fresh, mode: nextMode));
          notifyListeners();
        }
      },
      onError: (Object e) => debugPrint('HomeStore aiState listen failed: $e'),
    );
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
    final pcRaw = Map<String, dynamic>.from(d['pcViewers'] as Map? ?? {});
    pcViewers = [
      for (final e in pcRaw.entries)
        if (e.value is Map)
          PcViewerInfo(
            e.key,
            ((e.value as Map)['name'] as String?) ?? '윈도우 PC',
            ((e.value as Map)['at'] as num?)?.toInt() ?? 0,
          ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    status = CurrentStatus.fromMap(d['status']);
    _pushNativeStatus();
    totals = {
      for (final e in Map<String, dynamic>.from(d['totals'] as Map? ?? {}).entries)
        if (e.value is int) e.key: e.value as int,
    };
    badges = {
      for (final e in Map<String, dynamic>.from(d['badges'] as Map? ?? {}).entries)
        e.key: List<String>.from((e.value as Map?)?['days'] as List? ?? const []),
    };
    final cams = List<String>.from(d['cameras'] as List? ?? const []);
    _homeCameras = cams;
    if (isOwner) {
      // 주인: 이 폰의 카메라 목록이 기준. 집 문서와 다르면 올린다.
      _pushCameras();
      _reqSub ??= _home
          .collection('requests')
          .where('state', isEqualTo: 'wait')
          .snapshots()
          .listen(_onRequests, onError: (Object e) => debugPrint('HomeStore requests listen failed: $e'));
    } else {
      // 가족: 집 카메라를 그대로 받아 온다 (카메라 폰이 바뀌어도 자동 반영).
      _pairing.replaceCameras([for (final u in cams) ?PairInfo.parse(u)]);
    }
    if (names[uid] != _pairing.myName) _home.update({'names.$uid': _pairing.myName}).ignore();
    ready = true;
    error = null;
    _syncAiWatch();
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
    pcViewers = const [];
    status = null;
    totals = const {};
    badges = const {};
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

  /// 주인: 초대 링크를 만든다. 10분 동안만 쓸 수 있다.
  /// [link] false: QR에 넣는 catcam://join 링크 (찍으면 바로 가족).
  /// [link] true: 카톡으로 보내는 https 링크 (누르면 들어가기 요청 → 주인이 수락해야 들어온다).
  Future<String> createInvite({bool link = false}) async {
    final code = _newId(24);
    await _home.collection('invites').doc(code).set({
      'expiresAt': Timestamp.fromDate(DateTime.now().add(inviteValid)),
      'by': uid,
      'kind': link ? 'link' : 'qr',
    });
    final q = {'home': homeId, 'code': code};
    return link
        ? Uri(scheme: 'https', host: inviteHost, path: '/join', queryParameters: q).toString()
        : Uri(scheme: 'catcam', host: 'join', queryParameters: q).toString();
  }

  /// PC QR 코드인지 (catcam://pc?sid=...&sec=...&uid=...&pc=...).
  static ({String sid, String sec, String pcUid, String pcName})? parsePcPairing(String? text) {
    final uri = Uri.tryParse(text?.trim() ?? '');
    if (uri == null || uri.scheme != 'catcam' || uri.host != 'pc') return null;
    final sid = uri.queryParameters['sid'] ?? '';
    final sec = uri.queryParameters['sec'] ?? '';
    final pcUid = uri.queryParameters['uid'] ?? '';
    final pcName = (uri.queryParameters['pc'] ?? '윈도우 PC').trim();
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(sid)) return null;
    if (!RegExp(r'^[0-9a-f]{24}$').hasMatch(sec)) return null;
    if (pcUid.isEmpty || pcUid.length > 64) return null;
    return (sid: sid, sec: sec, pcUid: pcUid, pcName: pcName.isEmpty ? '윈도우 PC' : pcName);
  }

  /// 폰에서 PC QR을 찍고 '연결 허용'을 눌렀을 때:
  /// PC를 읽기 전용 뷰어(pcViewers)로 등록하고 pc_pairings/{sid}를 승인 완료로 바꾼다.
  Future<String?> approvePcPairing({
    required String sid,
    required String sec,
    required String pcUid,
    required String pcName,
  }) async {
    if (!available || !ready || homeId == null || uid == null) {
      return '인터넷에 연결된 뒤 다시 해 주세요';
    }
    final alreadyLinked = pcViewers.any((p) => p.uid == pcUid);
    if (!alreadyLinked && !hasDeviceSlot) {
      return '가족과 PC를 합쳐 최대 $maxRegisteredDevices대까지 등록할 수 있어요 (가족 ${members.length} + PC ${pcViewers.length}). 사용하지 않는 기기를 먼저 해제해 주세요.';
    }
    final safeName = pcName.length > 40 ? pcName.substring(0, 40) : pcName;
    final homeUpdates = <String, Object>{
      'pcViewers.$pcUid': {
        'name': safeName,
        'at': DateTime.now().millisecondsSinceEpoch,
      },
    };
    if (isOwner) {
      final localCams = _localCameraUris();
      _homeCameras = localCams;
      homeUpdates['cameras'] = localCams;
    }
    final batch = _db.batch()
      ..update(_db.collection('pc_pairings').doc(sid), {
        'sec': sec,
        'state': 'ok',
        'homeId': homeId!,
        'byUid': uid!,
      })
      ..update(_home, homeUpdates);
    try {
      await batch.commit();
      return null;
    } on FirebaseException catch (e) {
      debugPrint('approvePcPairing failed: $e');
      return e.code == 'permission-denied' || e.code == 'not-found'
          ? 'PC 화면의 QR이 만료되었거나 이미 사용됐어요. PC에서 새 QR을 띄워주세요.'
          : 'PC 연결에 실패했어요 (${e.code})';
    }
  }

  /// 연결된 PC 바탕화면 뷰어를 내 집에서 원격 해제한다.
  Future<void> removePcViewer(String pcUid) async {
    if (!ready || homeId == null) return;
    await _home.update({'pcViewers.$pcUid': FieldValue.delete()}).catchError((Object e) {
      debugPrint('removePcViewer failed: $e');
    });
  }

  /// 초대 링크인지. QR(catcam://join?home=..&code=..)이면 (homeId, code, false),
  /// 카톡 링크(https://[inviteHost]/join?...)면 (homeId, code, true).
  static (String, String, bool)? parseInvite(String? text) {
    final uri = Uri.tryParse(text?.trim() ?? '');
    if (uri == null) return null;
    final bool viaLink;
    if (uri.scheme == 'catcam' && uri.host == 'join') {
      // 웹 초대 페이지가 앱을 다시 열 때도 catcam://join으로 온다 → 그 경우는 link=1이 붙어 있다.
      viaLink = uri.queryParameters['link'] == '1';
    } else if (uri.scheme == 'https' && uri.host == inviteHost && uri.path.startsWith('/join')) {
      viaLink = true;
    } else {
      return null;
    }
    final h = uri.queryParameters['home'] ?? '', c = uri.queryParameters['code'] ?? '';
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(h) || !RegExp(r'^[0-9a-f]{24}$').hasMatch(c)) return null;
    return (h, c, viaLink);
  }

  // ---- 카톡 링크: 들어가기 요청 → 주인 수락 ----

  void _onRequests(QuerySnapshot<Map<String, dynamic>> q) {
    requests = [
      for (final d in q.docs)
        JoinRequest(d.id, (d.data()['name'] as String?) ?? PairingStore.defaultViewerName,
            (d.data()['code'] as String?) ?? '', (d.data()['at'] as int?) ?? 0),
    ]..sort((a, b) => a.at.compareTo(b.at));
    notifyListeners();
  }

  /// 가족(링크를 누른 사람): 주인에게 들어가기 요청을 보낸다. 실패하면 사람이 읽을 문구.
  Future<String?> requestJoin(String targetHome, String code) async {
    if (!available || uid == null) return '인터넷에 연결된 뒤 다시 해 주세요';
    if (targetHome == homeId) return '이미 이 가족이에요';
    try {
      await _db.collection('homes').doc(targetHome).collection('requests').doc(uid).set({
        'name': _pairing.myName,
        'code': code,
        'at': DateTime.now().millisecondsSinceEpoch,
        'state': 'wait',
      });
    } on FirebaseException catch (e) {
      debugPrint('requestJoin failed: $e');
      return e.code == 'permission-denied'
          ? '초대 링크가 만료됐거나 이미 쓰였어요. 주인에게 새 링크를 받아 주세요.'
          : '요청을 못 보냈어요 (${e.code})';
    }
    await _p?.setString(_kPendingHome, targetHome);
    _watchPending(targetHome);
    return null;
  }

  /// 내 요청 상태를 지켜보다가 주인이 수락하면 그 집으로 옮긴다.
  void _watchPending(String targetHome) {
    _pendingSub?.cancel();
    pendingHome = targetHome;
    notifyListeners();
    _pendingSub = _db.collection('homes').doc(targetHome).collection('requests').doc(uid).snapshots().listen(
      (snap) async {
        final state = snap.data()?['state'];
        if (state == 'ok') {
          await _clearPending();
          await _moveTo(targetHome);
        } else if (state == 'no' || !snap.exists) {
          await _clearPending();
          joinNotice = state == 'no' ? '주인이 들어가기 요청을 거절했어요' : null;
          notifyListeners();
        }
      },
      onError: (Object e) async {
        // 주인이 요청을 지웠으면 읽을 수 없다 → 기다리기 끝.
        debugPrint('pending request listen failed: $e');
        await _clearPending();
        notifyListeners();
      },
    );
  }

  /// 요청 결과를 알려 줄 한 줄 (가족 카드에 잠깐 보인다).
  String? joinNotice;

  Future<void> _clearPending() async {
    _pendingSub?.cancel();
    _pendingSub = null;
    pendingHome = null;
    await _p?.remove(_kPendingHome);
  }

  /// 가족: 보낸 요청 취소 (주인 화면에서는 남아 있다가 만료 후 수락이 안 된다).
  Future<void> cancelRequest() async {
    await _clearPending();
    notifyListeners();
  }

  /// 주인: 요청 수락 → 가족으로 추가하고, 쓴 링크 코드는 지운다 (한 번만 쓸 수 있게).
  Future<String?> approve(JoinRequest r) async {
    if (!isOwner) return null;
    if (!hasDeviceSlot) {
      return '등록 가능한 기기($maxRegisteredDevices대)가 다 찼어요 (가족 ${members.length} + PC ${pcViewers.length})';
    }
    final batch = _db.batch()
      ..update(_home, {
        'members': FieldValue.arrayUnion([r.uid]),
        'names.${r.uid}': r.name,
        'approved': r.uid,
      })
      ..update(_home.collection('requests').doc(r.uid), {'state': 'ok'})
      ..delete(_home.collection('invites').doc(r.code));
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      debugPrint('approve failed: $e');
      return '수락하지 못했어요 (${e.code})';
    }
    return null;
  }

  /// 주인: 요청 거절.
  Future<void> reject(JoinRequest r) async {
    if (!isOwner) return;
    await _home.collection('requests').doc(r.uid).update({'state': 'no'}).catchError((Object e) {
      debugPrint('reject failed: $e');
    });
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
          ? '초대 QR이 만료됐거나 등록 가능한 기기(가족·PC 합계 $maxRegisteredDevices대)가 다 찼어요. 주인에게 확인해 주세요.'
          : '가족에 들어가지 못했어요 (${e.code})';
    }
    await _moveTo(targetHome);
    return null;
  }

  /// 예전 내 집은 그대로 두고 (나 혼자였으면 버려진다) 새 집으로 옮긴다.
  Future<void> _moveTo(String targetHome) async {
    _homeSub?.cancel();
    _daysSub?.cancel();
    homeId = targetHome;
    ready = false;
    await _p?.setString(_kHomeId, targetHome);
    _listen();
    notifyListeners();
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
    DateTime? carry; // 맨 앞의 1분 미만 구간: 버리고 그 시작을 다음 구간에 넘긴다.
    for (var i = 0; i < all.length; i++) {
      final e = all[i];
      final last = i == all.length - 1;
      final start = e.time;
      final end = last ? now : all[i + 1].time;
      if (!end.isAfter(dayStart) || !start.isBefore(dayEnd)) continue;
      final seg = StatusSegment(
        e,
        carry ?? (start.isBefore(dayStart) ? dayStart : start),
        end.isAfter(dayEnd) ? dayEnd : end,
        ongoing: last && now.isBefore(dayEnd),
      );
      // 1분 미만으로 끝난 구간은 따로 안 보여주고 앞 구간에 붙인다. 같은 상태가 이어지면 한 줄로 합친다.
      carry = null;
      final prev = out.lastOrNull;
      if (!seg.ongoing && seg.duration < mergeWindow && prev == null) {
        carry = seg.start;
      } else if (!seg.ongoing && seg.duration < mergeWindow && prev != null) {
        out[out.length - 1] = StatusSegment(prev.event, prev.start, seg.end, ongoing: false);
      } else if (prev != null && prev.status == seg.status) {
        out[out.length - 1] = StatusSegment(prev.event, prev.start, seg.end, ongoing: seg.ongoing);
      } else {
        out.add(seg);
      }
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

  /// 이 시간보다 짧게 이어진 상태는 따로 남기지 않는다 (버튼을 왔다 갔다 눌러도 1분짜리 기록이 안 쌓이게).
  static const mergeWindow = Duration(minutes: 1);

  /// 지금부터 [s] 상태 시작 (이전 상태는 지금 끝난다). 이미 그 상태면 아무것도 안 한다.
  /// 지금 상태가 시작된 지 1분이 안 됐으면 새 기록을 만들지 않고 그 기록을 [s]로 바꾼다.
  /// 그러다 바로 앞 기록과 같은 상태가 되면 앞 기록에 합친다 (산책 → 집 → 산책을 빨리 누르면 산책 한 줄).
  /// 달성은 조용히 기록만 한다 (팝업 없음).
  Future<void> setStatus(PetStatus s) async {
    if (!ready || uid == null || status?.status == s) return;
    final now = DateTime.now();
    final all = _allEvents;
    final cur = all.lastOrNull;
    final prev = all.length >= 2 ? all[all.length - 2] : null;
    final quick = cur != null && now.difference(cur.time) < mergeWindow;

    final day = today;
    final batch = _db.batch();
    final homeUpdate = <String, Object>{};
    PetEvent? added;

    if (quick) {
      final curDay = dayKey(cur.time);
      final ref = _home.collection('days').doc(curDay);
      days = {...days, curDay: eventsOn(curDay).where((x) => x.at != cur.at || x.by != cur.by).toList()};
      batch.update(ref, {'events': FieldValue.arrayRemove([cur.toMap()])});
      totals = {...totals, cur.status.name: max(0, (totals[cur.status.name] ?? 0) - 1)};
      homeUpdate['totals.${cur.status.name}'] = FieldValue.increment(-1);
      if (prev != null && prev.status == s) {
        // 앞 기록에 합친다: 앞 상태가 그대로 이어진 것으로.
        status = CurrentStatus(prev.status, prev.byName, prev.at, byAi: prev.byAi);
        homeUpdate['status'] = prev.toMap();
      } else {
        added = PetEvent(status: s, by: uid!, byName: _pairing.myName, at: cur.at);
        days = {...days, curDay: [...eventsOn(curDay), added]..sort((a, b) => a.at.compareTo(b.at))};
        batch.update(ref, {'events': FieldValue.arrayUnion([added.toMap()])});
      }
    } else {
      added = PetEvent(status: s, by: uid!, byName: _pairing.myName, at: now.millisecondsSinceEpoch);
      days = {...days, day: [...eventsOn(day), added]};
      batch.set(_home.collection('days').doc(day), {
        'events': FieldValue.arrayUnion([added.toMap()]),
      }, SetOptions(merge: true));
    }

    if (added != null) {
      status = CurrentStatus(s, added.byName, added.at);
      homeUpdate['status'] = added.toMap();
      totals = {...totals, s.name: (totals[s.name] ?? 0) + 1};
      homeUpdate['totals.${s.name}'] = FieldValue.increment(1);
    }
    for (final a in _newlyEarned()) {
      final first = earnedDays(a.id).isEmpty;
      badges = {...badges, a.id: [...?badges[a.id], day]};
      homeUpdate['badges.${a.id}.days'] = FieldValue.arrayUnion([day]);
      if (first) homeUpdate['badges.${a.id}.first'] = day;
    }
    _pushNativeStatus();
    notifyListeners();

    batch.update(_home, homeUpdate);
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
    batch.update(_home, {
      'totals.${e.status.name}': FieldValue.increment(-1),
      if (wasCurrent) 'status': prev?.toMap() ?? FieldValue.delete(),
    });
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
    _syncAiWatch();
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

  // ---------------- 달성 ----------------
  // 기록 개수로 계산한다. 받으면 달성 탭에만 표시되고, 따로 팝업은 띄우지 않는다.

  /// 그날 [s] 횟수 = 타임라인 줄 수 (1분 미만으로 왔다 갔다 한 건 안 센다).
  int countOn(String day, PetStatus? s) =>
      segmentsOn(DateTime.parse(day)).where((g) => dayKey(g.event.time) == day && (s == null || g.status == s)).length;

  int total(PetStatus? s) => s == null ? totals.values.fold(0, (a, b) => a + b) : (totals[s.name] ?? 0);

  /// 오늘부터 거꾸로 하루 1번 이상 기록된 날이 이어진 일수. 오늘 기록이 없으면 어제부터 센다.
  int streak(PetStatus? s) {
    bool has(DateTime d) => countOn(dayKey(d), s) > 0;
    var d = DateTime.now();
    if (!has(d)) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (has(d)) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  int familyOn(String day) => eventsOn(day).map((e) => e.by).toSet().length;

  /// 진행도 (현재값, 목표). daily·family는 오늘 기준.
  (int, int) progress(AchievementDef a) => switch (a.type) {
        AchievementType.daily => (countOn(today, a.status), a.goal),
        AchievementType.total => (total(a.status), a.goal),
        AchievementType.streak => (streak(a.status), a.goal),
        AchievementType.family => (familyOn(today), a.goal),
      };

  List<String> earnedDays(String id) => badges[id] ?? const [];
  bool earned(String id) => earnedDays(id).isNotEmpty;
  int get earnedCount => achievementDefs.where((a) => earned(a.id)).length;

  List<AchievementDef> _newlyEarned() => [
        for (final a in achievementDefs)
          if (progress(a).$1 >= a.goal && (a.repeatable ? !earnedDays(a.id).contains(today) : !earned(a.id))) a,
      ];

  CurrentStatus? _nativeSent;

  /// 폰 위젯·떠다니는 치즈(안드로이드·아이폰)에도 지금 상태와 동작 종류를 보낸다.
  void _pushNativeStatus() {
    if (_pairing.role != DeviceRole.viewer) return;
    final s = status, sent = _nativeSent;
    if (s == null && sent == null) return;
    if (s != null && sent != null && s.status == sent.status && s.at == sent.at) return;
    _nativeSent = s;
    NativeBridge.setPetStatus(s == null ? null : (s.status.nowText, s.at, s.byName, s.status.name));
  }

  static String _newId(int hexLen) {
    final r = Random.secure();
    return List.generate(hexLen ~/ 2, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
