import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../app_config.dart';
import '../native/native_bridge.dart';
import 'pair_info.dart';

/// 역할·연동 정보 저장소. 화면들이 같이 구독한다 (docs/PROTOCOL.md 4-1).
///
/// 저장 키는 예전 네이티브 앱과 같은 이름이다. 예전 앱에서 업데이트하면 네이티브 쪽(MainActivity.kt / AppDelegate.swift)이
/// 첫 실행 때 예전 값을 이 저장소로 한 번 옮겨 준다 → 카메라 ID·비밀키·연동 목록이 그대로 유지된다.
class PairingStore extends ChangeNotifier {
  PairingStore._();
  static final instance = PairingStore._();

  /// 뷰어 1명이 연동할 수 있는 카메라 수.
  static const maxCameras = 3;

  /// 카메라 1대를 볼 수 있는 사람 수.
  static const maxViewers = 3;

  static const defaultCameraName = PairInfo.defaultName;
  static const defaultViewerName = '보는 사람';
  static const nameMax = 20;

  static const _kRole = 'role';
  static const _kCameraId = 'camera_id';
  static const _kCameraSecret = 'camera_secret';
  static const _kCameraName = 'camera_name';
  static const _kMembers = 'camera_members';
  static const _kBlocked = 'camera_blocked';
  static const _kCameras = 'cameras';
  static const _kSelected = 'selected_camera';
  static const _kViewerId = 'viewer_id';
  static const _kViewerName = 'viewer_name';
  static const _kAiEnabled = 'ai_enabled';
  static const _kAiDevMode = 'ai_developer_mode';
  static const _kBehaviorNotifEnabled = 'behavior_notif_enabled';
  static const _kCatSkin = 'cat_skin';
  static const _kCatBreed = 'cat_breed';
  static const _kAiDailyDate = 'ai_behavior_daily_date';
  static const _kAiDailyCount = 'ai_behavior_daily_count';

  /// 하루 최대 행동 변화 전송/알림 횟수 (초과 시 기본 상태 유지).
  static const maxDailyAiBehaviorEvents = 30;

  static String normalizeSkin(String? raw) => raw == 'classic' ? 'classic' : 'nanobanana';

  late SharedPreferences _p;

  DeviceRole role = DeviceRole.unset;
  List<SavedCamera> cameras = const [];
  String? selectedId;
  String myName = defaultViewerName;
  String cameraName = defaultCameraName;
  List<ViewerMember> members = const [];
  bool aiEnabled = true;
  bool aiDeveloperMode = false;
  bool behaviorNotifEnabled = false;
  String catSkin = 'nanobanana';
  String catBreed = 'cheese_tabby';

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    role = DeviceRole.values.firstWhere(
      (r) => r.name == _p.getString(_kRole),
      orElse: () => DeviceRole.unset,
    );
    cameras = _parseCameras(_p.getString(_kCameras));
    final sel = _p.getString(_kSelected);
    selectedId = cameras.any((c) => c.id == sel) ? sel : cameras.firstOrNull?.id;
    myName = _p.getString(_kViewerName) ?? defaultViewerName;
    cameraName = _p.getString(_kCameraName) ?? defaultCameraName;
    members = _parseMembers(_p.getString(_kMembers));
    aiEnabled = _p.getBool(_kAiEnabled) ?? true;
    aiDeveloperMode = AppConfig.showDevTools && (_p.getBool(_kAiDevMode) ?? false);
    if (!AppConfig.showDevTools) {
      unawaited(NativeBridge.setAiDeveloperMode(false));
    }
    behaviorNotifEnabled = _p.getBool(_kBehaviorNotifEnabled) ?? false;
    catSkin = normalizeSkin(_p.getString(_kCatSkin));
    catBreed = _p.getString(_kCatBreed) ?? 'cheese_tabby';
    notifyListeners();
  }

  void setCatBreed(String breedId) {
    if (catBreed == breedId) return;
    catBreed = breedId;
    _p.setString(_kCatBreed, breedId);
    unawaited(NativeBridge.setCatBreed(breedId));
    notifyListeners();
  }

  void setCatSkin(String skin) {
    final norm = normalizeSkin(skin);
    if (catSkin == norm) return;
    catSkin = norm;
    _p.setString(_kCatSkin, norm);
    unawaited(NativeBridge.setCatSkin(norm));
    notifyListeners();
  }

  void setAiEnabled(bool on) {
    if (aiEnabled == on) return;
    aiEnabled = on;
    _p.setBool(_kAiEnabled, on);
    notifyListeners();
  }

  void setAiDeveloperMode(bool on) {
    if (aiDeveloperMode == on) return;
    aiDeveloperMode = on;
    _p.setBool(_kAiDevMode, on);
    unawaited(NativeBridge.setAiDeveloperMode(on));
    notifyListeners();
  }

  void setBehaviorNotifEnabled(bool on) {
    if (behaviorNotifEnabled == on) return;
    behaviorNotifEnabled = on;
    _p.setBool(_kBehaviorNotifEnabled, on);
    notifyListeners();
  }

  static String _todayKey() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  int get todayAiBehaviorCount {
    final today = _todayKey();
    if (_p.getString(_kAiDailyDate) != today) return 0;
    return _p.getInt(_kAiDailyCount) ?? 0;
  }

  bool get canPublishAiBehaviorToday => todayAiBehaviorCount < maxDailyAiBehaviorEvents;

  /// 오늘 행동 변화 전송 횟수를 1 증가시킨다.
  int recordAiBehaviorPublished() {
    final today = _todayKey();
    final prev = _p.getString(_kAiDailyDate) == today ? (_p.getInt(_kAiDailyCount) ?? 0) : 0;
    final next = prev + 1;
    _p.setString(_kAiDailyDate, today);
    _p.setInt(_kAiDailyCount, next);
    return next;
  }

  void setRole(DeviceRole r) {
    role = r;
    _p.setString(_kRole, r.name);
    unawaited(NativeBridge.setViewerMode(r == DeviceRole.viewer));
    notifyListeners();
  }

  // ---- 카메라 쪽 ----

  /// 이 카메라의 연동 정보. 처음 호출 시 ID·비밀키를 만든다. [host]는 지금 와이파이 IP (외부망이면 빈 값).
  PairInfo cameraInfo({String host = ''}) {
    var id = _p.getString(_kCameraId);
    if (id == null) {
      id = const Uuid().v4();
      _p.setString(_kCameraId, id);
    }
    var secret = _p.getString(_kCameraSecret);
    if (secret == null) {
      secret = _newSecret();
      _p.setString(_kCameraSecret, secret);
    }
    return PairInfo(id: id, key: secret, host: host, name: cameraName);
  }

  void setCameraName(String name) {
    final v = clean(name);
    cameraName = v.isEmpty ? defaultCameraName : v;
    _p.setString(_kCameraName, cameraName);
    notifyListeners();
  }

  /// 비밀키를 새로 만든다 → 기존에 연동된 뷰어는 전부 다시 QR을 찍어야 한다. 보는 사람 목록도 비운다.
  void resetCameraKey() {
    _p.setString(_kCameraSecret, _newSecret());
    _p.remove(_kMembers);
    _p.remove(_kBlocked);
    members = const [];
    notifyListeners();
  }

  /// 뷰어가 보낸 키가 맞는지 (시간차 공격 방지용 상수 시간 비교).
  bool isValidKey(String? key) {
    final secret = _p.getString(_kCameraSecret);
    if (secret == null || key == null) return false;
    final a = utf8.encode(secret), b = utf8.encode(key);
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// 뷰어 [viewerId]가 보려고 할 때: 이미 등록된 사람이면 별명만 갱신하고 OK,
  /// 새 사람이면 [maxViewers]명이 안 찼을 때만 등록. 내보낸 사람은 "새 QR" 전까지 거절.
  Admission admit(String viewerId, String name, [String device = '']) {
    if (_blocked().contains(viewerId)) return Admission.removed;
    final list = members;
    final cleanName = clean(name).isEmpty ? defaultViewerName : clean(name);
    final cleanDevice = device.trim().length > 40 ? device.trim().substring(0, 40) : device.trim();
    List<ViewerMember> updated;
    if (list.any((m) => m.id == viewerId)) {
      updated = [
        for (final m in list)
          m.id == viewerId ? ViewerMember(m.id, cleanName, cleanDevice.isEmpty ? m.device : cleanDevice) : m,
      ];
    } else if (list.length >= maxViewers) {
      return Admission.full;
    } else {
      updated = [...list, ViewerMember(viewerId, cleanName, cleanDevice)];
    }
    if (!listEquals(updated, list)) {
      members = updated;
      _p.setString(_kMembers, _membersJson(updated));
      notifyListeners();
    }
    return Admission.ok;
  }

  /// 보는 사람 내보내기 ("새 QR"을 누르기 전까진 다시 못 들어온다).
  void removeMember(String viewerId) {
    members = members.where((m) => m.id != viewerId).toList();
    _p.setString(_kMembers, _membersJson(members));
    _p.setStringList(_kBlocked, {..._blocked(), viewerId}.toList());
    notifyListeners();
  }

  Set<String> _blocked() {
    // 예전 안드로이드는 JSON 문자열, 예전 iOS·지금은 문자열 목록으로 저장했다.
    final v = _p.get(_kBlocked);
    if (v is List) return v.cast<String>().toSet();
    if (v is String) {
      try {
        return (jsonDecode(v) as List).cast<String>().toSet();
      } catch (_) {}
    }
    return {};
  }

  // ---- 뷰어 쪽 ----

  /// 이 뷰어 기기의 고유 ID (카메라가 보는 사람을 구분하는 데 쓴다). PROTOCOL: 소문자 UUID.
  String viewerId() {
    var id = _p.getString(_kViewerId);
    if (id == null) {
      id = const Uuid().v4();
      _p.setString(_kViewerId, id);
    }
    return id.toLowerCase();
  }

  void setMyName(String name) {
    final v = clean(name);
    myName = v.isEmpty ? defaultViewerName : v;
    _p.setString(_kViewerName, myName);
    notifyListeners();
  }

  /// QR로 카메라 추가. 이미 있는 카메라면 키·이름만 갱신 (별명 유지). 최대 [maxCameras]대.
  AddResult addCamera(PairInfo info) {
    final AddResult result;
    final List<SavedCamera> updated;
    if (cameras.any((c) => c.id == info.id)) {
      result = AddResult.updated;
      updated = [for (final c in cameras) c.id == info.id ? c.copyWith(info: info) : c];
    } else {
      if (cameras.length >= maxCameras) return AddResult.full;
      result = AddResult.added;
      updated = [...cameras, SavedCamera(info)];
    }
    _saveCameras(updated);
    select(info.id);
    return result;
  }

  /// 가족 폰: 집(주인)의 카메라 목록으로 통째로 바꾼다. 내가 붙인 별명은 같은 카메라면 유지.
  void replaceCameras(List<PairInfo> infos) {
    final updated = [
      for (final info in infos.take(maxCameras))
        SavedCamera(info, cameras.where((c) => c.id == info.id).firstOrNull?.alias),
    ];
    final same = updated.length == cameras.length &&
        [for (var i = 0; i < updated.length; i++) updated[i].info == cameras[i].info].every((x) => x);
    if (same) return;
    _saveCameras(updated);
    if (!updated.any((c) => c.id == selectedId)) select(updated.firstOrNull?.id);
  }

  void removeCamera(String id) {
    final updated = cameras.where((c) => c.id != id).toList();
    _saveCameras(updated);
    if (selectedId == id) select(updated.firstOrNull?.id);
  }

  void renameCamera(String id, String alias) {
    final v = clean(alias);
    _saveCameras([
      for (final c in cameras) c.id == id ? (v.isEmpty ? c.copyWith(clearAlias: true) : c.copyWith(alias: v)) : c,
    ]);
  }

  /// 카메라가 연결 때 알려준 최신 카메라 이름으로 갱신 (가족 초대 QR에도 이 이름이 들어간다).
  void updateCameraName(String id, String name) {
    final v = clean(name);
    if (v.isEmpty || !cameras.any((c) => c.id == id && c.info.name != v)) return;
    _saveCameras([for (final c in cameras) c.id == id ? c.copyWith(info: c.info.copyWith(name: v)) : c]);
  }

  void select(String? id) {
    selectedId = id;
    if (id == null) {
      _p.remove(_kSelected);
    } else {
      _p.setString(_kSelected, id);
    }
    notifyListeners();
  }

  void _saveCameras(List<SavedCamera> list) {
    cameras = list;
    _p.setString(
      _kCameras,
      jsonEncode([
        for (final c in list) {'uri': c.info.toUri(), 'alias': c.alias ?? ''},
      ]),
    );
    notifyListeners();
  }

  // ---- 저장 형식 (JSON) ----

  static List<SavedCamera> _parseCameras(String? json) {
    if (json == null) return const [];
    try {
      final out = <SavedCamera>[];
      for (final o in jsonDecode(json) as List) {
        final info = PairInfo.parse((o as Map)['uri'] as String?);
        if (info == null) continue;
        final alias = (o['alias'] as String?) ?? '';
        out.add(SavedCamera(info, alias.isEmpty ? null : alias));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static String _membersJson(List<ViewerMember> list) => jsonEncode([
        for (final m in list) {'id': m.id, 'name': m.name, 'device': m.device},
      ]);

  static List<ViewerMember> _parseMembers(String? json) {
    if (json == null) return const [];
    try {
      return [
        for (final o in jsonDecode(json) as List)
          if (((o as Map)['id'] as String? ?? '').isNotEmpty)
            ViewerMember(o['id'] as String, (o['name'] as String?) ?? '', (o['device'] as String?) ?? ''),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// 별명·이름 다듬기: 줄바꿈·연속 공백 정리, 앞뒤 공백 제거, [nameMax]자까지.
  static String clean(String name) {
    final v = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    final chars = v.characters;
    return chars.length > nameMax ? chars.take(nameMax).toString() : v;
  }

  static String _newSecret() {
    final r = Random.secure();
    return List.generate(24, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
