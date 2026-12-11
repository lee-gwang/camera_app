import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../rtc/cloud_signaling.dart';
import '../rtc/viewer_client.dart';

/// 사용자별 하루 사용량 기록 (대시보드용).
/// - 사용자 = Firebase 익명 로그인 uid (앱 설치마다 하나)
/// - 문서: `usage/{uid}/days/{yyyy-MM-dd}` (기기 현지 날짜), merge + increment
/// - 매 연결마다 쓰지 않고 기기 로컬(SharedPreferences)에 하루치를 모았다가, 날짜가 바뀌면 하루 1회만 일괄 전송한다.
/// - 기록이 실패해도 시청에는 영향 없으며, 미전송분은 로컬에 남아 다음 기회에 재전송된다.
abstract final class UsageLog {
  static const _kPending = 'usage_pending_v1';
  static bool _flushing = false;
  static Future<void> _serial = Future<void>.value();

  /// 앱 시작 시: Firebase가 있고 로그인 전이면 익명 로그인 후 미전송(전날 이전) 사용량을 전송한다.
  static Future<void> ensureSignedIn() async {
    if (!CloudSignaling.isAvailable) return;
    final auth = FirebaseAuth.instance;
    if (auth.currentUser == null) {
      try {
        await auth.signInAnonymously();
      } catch (e) {
        debugPrint('UsageLog anonymous sign-in failed: $e');
        return;
      }
    }
    unawaited(flushCompletedDays());
  }

  /// 연결 1회 결과를 로컬 버킷에 누적하고, 날짜가 지난 버킷이 있으면 전송한다.
  static void _record({
    required bool success,
    required int watchSeconds,
    required String cameraId,
    LinkStats? link,
  }) {
    final now = DateTime.now();
    _serial = _serial.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final pending = _loadPending(prefs);
        final day = _day(now);
        final pDay = _day(pacificTime(now));
        final bytes = link?.bytesReceived ?? 0;

        final bucket = Map<String, dynamic>.from(pending[day] as Map? ?? const {});
        void addInt(String k, int delta) {
          if (delta == 0) return;
          bucket[k] = ((bucket[k] as num?)?.toInt() ?? 0) + delta;
        }

        addInt('connectAttempts', 1);
        addInt(success ? 'connectSuccess' : 'connectFail', 1);
        addInt('watchSeconds', watchSeconds);
        addInt('bytesReceived', bytes);

        final cams = Set<String>.from((bucket['cameraIds'] as List? ?? const []).cast<String>())..add(cameraId);
        bucket['cameraIds'] = cams.toList();

        final quota = Map<String, dynamic>.from(bucket['quotaAttempts'] as Map? ?? const {});
        quota[pDay] = ((quota[pDay] as num?)?.toInt() ?? 0) + 1;
        bucket['quotaAttempts'] = quota;

        if (link != null && link.route.isNotEmpty) {
          final routeKey = 'route${link.route[0].toUpperCase()}${link.route.substring(1)}';
          addInt(routeKey, 1);
          if (link.route == LinkStats.turn) addInt('turnBytes', bytes);
        }

        pending[day] = bucket;
        await prefs.setString(_kPending, jsonEncode(pending));
      } catch (e) {
        debugPrint('UsageLog local save failed: $e');
      }
      await flushCompletedDays();
    });
  }

  /// 오늘 이전(완료된) 날짜의 로컬 누적 사용량을 하루 1건씩 Firestore로 전송한다.
  static Future<void> flushCompletedDays() async {
    if (_flushing || !CloudSignaling.isAvailable) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _flushing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = _loadPending(prefs);
      if (pending.isEmpty) return;

      final today = _day(DateTime.now());
      final readyDays = pending.keys.where((d) => d.compareTo(today) < 0).toList()..sort();
      if (readyDays.isEmpty) return;

      final platform = Platform.isIOS ? 'ios' : 'android';
      var changed = false;
      for (final day in readyDays) {
        final raw = pending[day];
        if (raw is! Map) {
          pending.remove(day);
          changed = true;
          continue;
        }
        final b = Map<String, dynamic>.from(raw);
        final data = <String, Object>{
          'connectAttempts': FieldValue.increment((b['connectAttempts'] as num?)?.toInt() ?? 0),
          'connectSuccess': FieldValue.increment((b['connectSuccess'] as num?)?.toInt() ?? 0),
          'connectFail': FieldValue.increment((b['connectFail'] as num?)?.toInt() ?? 0),
          'watchSeconds': FieldValue.increment((b['watchSeconds'] as num?)?.toInt() ?? 0),
          'bytesReceived': FieldValue.increment((b['bytesReceived'] as num?)?.toInt() ?? 0),
          'platform': platform,
        };
        final cams = (b['cameraIds'] as List? ?? const []).cast<String>();
        if (cams.isNotEmpty) data['cameraIds'] = FieldValue.arrayUnion(cams);

        final quotaRaw = Map<String, dynamic>.from(b['quotaAttempts'] as Map? ?? const {});
        if (quotaRaw.isNotEmpty) {
          data['quotaAttempts'] = {
            for (final e in quotaRaw.entries) e.key: FieldValue.increment((e.value as num?)?.toInt() ?? 0),
          };
        }
        for (final k in const ['routeDirect', 'routeStun', 'routeTurn', 'turnBytes']) {
          final v = (b[k] as num?)?.toInt() ?? 0;
          if (v > 0) data[k] = FieldValue.increment(v);
        }

        try {
          await FirebaseFirestore.instance
              .collection('usage')
              .doc(uid)
              .collection('days')
              .doc(day)
              .set(data, SetOptions(merge: true));
          pending.remove(day);
          changed = true;
        } catch (e) {
          debugPrint('UsageLog flush($day) failed: $e');
          break;
        }
      }
      if (changed) {
        if (pending.isEmpty) {
          await prefs.remove(_kPending);
        } else {
          await prefs.setString(_kPending, jsonEncode(pending));
        }
      }
    } finally {
      _flushing = false;
    }
  }

  static Map<String, dynamic> _loadPending(SharedPreferences prefs) {
    final raw = prefs.getString(_kPending);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  static String _day(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// 미국 태평양 시각 (America/Los_Angeles). 서머타임: 3월 둘째 일요일 02시 ~ 11월 첫째 일요일 02시 (현지).
  @visibleForTesting
  static DateTime pacificTime(DateTime t) {
    final utc = t.toUtc();
    DateTime nthSunday(int year, int month, int n) {
      final first = DateTime.utc(year, month, 1);
      final offset = (DateTime.sunday - first.weekday) % 7;
      return DateTime.utc(year, month, 1 + offset + 7 * (n - 1));
    }

    // 시작: PST 02:00 = UTC 10:00, 끝: PDT 02:00 = UTC 09:00
    final start = nthSunday(utc.year, 3, 2).add(const Duration(hours: 10));
    final end = nthSunday(utc.year, 11, 1).add(const Duration(hours: 9));
    final dst = !utc.isBefore(start) && utc.isBefore(end);
    return utc.subtract(Duration(hours: dst ? 7 : 8));
  }
}

/// 뷰어의 연결 시도 1회. [onConnected] 후 [finish]하면 성공, 바로 [finish]하면 실패로 센다.
class UsageSession {
  UsageSession(this.cameraId);

  final String cameraId;
  final _enabled = CloudSignaling.isAvailable;
  final _clock = Stopwatch();
  bool _connected = false;
  bool _finished = false;
  LinkStats? _link;

  bool get isOpen => !_finished;

  void onConnected() {
    if (_finished || _connected) return;
    _connected = true;
    _clock.start();
  }

  /// 백그라운드 유예 등으로 화면을 보지 않는 동안 시청 시간 카운트를 일시정지한다.
  void pause() {
    if (!_finished && _connected && _clock.isRunning) _clock.stop();
  }

  /// 다시 화면으로 돌아왔을 때 시청 시간 카운트를 재개한다.
  void resume() {
    if (!_finished && _connected && !_clock.isRunning) _clock.start();
  }

  /// 연결 중 주기적으로: 마지막으로 본 경로·누적 수신 바이트.
  void updateLink(LinkStats stats) {
    if (!_finished) _link = stats;
  }

  /// 연결이 끝났을 때 (실패·끊김·사용자가 끊음·화면 닫힘). 여러 번 불러도 한 번만 기록.
  void finish() {
    if (_finished) return;
    _finished = true;
    if (!_enabled) return;
    UsageLog._record(
      success: _connected,
      watchSeconds: _clock.elapsed.inSeconds,
      cameraId: cameraId,
      link: _link,
    );
  }
}
