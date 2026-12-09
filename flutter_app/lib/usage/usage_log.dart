import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../rtc/cloud_signaling.dart';
import '../rtc/viewer_client.dart';

/// 사용자별 하루 사용량 기록 (대시보드용).
/// - 사용자 = Firebase 익명 로그인 uid (앱 설치마다 하나)
/// - 문서: `usage/{uid}/days/{yyyy-MM-dd}` (기기 현지 날짜), merge + increment
/// - 뷰어 연결 1회가 끝날 때 쓰기 1번. 기록이 실패해도 시청에는 영향 없음 (로그만 남김).
abstract final class UsageLog {
  /// 앱 시작 시: Firebase가 있고 로그인 전이면 익명 로그인.
  static Future<void> ensureSignedIn() async {
    if (!CloudSignaling.isAvailable) return;
    final auth = FirebaseAuth.instance;
    if (auth.currentUser != null) return;
    try {
      await auth.signInAnonymously();
    } catch (e) {
      debugPrint('UsageLog anonymous sign-in failed: $e');
    }
  }

  static void _write({required bool success, required int watchSeconds, required String cameraId, LinkStats? link}) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      debugPrint('UsageLog: not signed in, skip usage');
      return;
    }
    final now = DateTime.now();
    final bytes = link?.bytesReceived ?? 0;
    final data = <String, Object>{
      'connectAttempts': FieldValue.increment(1),
      'connectSuccess': FieldValue.increment(success ? 1 : 0),
      'connectFail': FieldValue.increment(success ? 0 : 1),
      'watchSeconds': FieldValue.increment(watchSeconds),
      'bytesReceived': FieldValue.increment(bytes),
      'platform': Platform.isIOS ? 'ios' : 'android',
      'cameraIds': FieldValue.arrayUnion([cameraId]),
      // Firestore 무료 한도는 미국 태평양 날짜 기준으로 초기화 → 대시보드가 그 날짜로 다시 묶을 수 있게.
      'quotaAttempts': {_day(pacificTime(now)): FieldValue.increment(1)},
    };
    // 경로별 연결 수 (routeDirect/routeStun/routeTurn), TURN이면 중계 바이트도 따로.
    if (link != null) {
      data['route${link.route[0].toUpperCase()}${link.route.substring(1)}'] = FieldValue.increment(1);
      if (link.route == LinkStats.turn) data['turnBytes'] = FieldValue.increment(bytes);
    }
    FirebaseFirestore.instance
        .collection('usage')
        .doc(uid)
        .collection('days')
        .doc(_day(now))
        .set(data, SetOptions(merge: true))
        .catchError((Object e) => debugPrint('UsageLog write failed: $e'));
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

  /// 연결 중 주기적으로: 마지막으로 본 경로·누적 수신 바이트.
  void updateLink(LinkStats stats) {
    if (!_finished) _link = stats;
  }

  /// 연결이 끝났을 때 (실패·끊김·사용자가 끊음·화면 닫힘). 여러 번 불러도 한 번만 기록.
  void finish() {
    if (_finished) return;
    _finished = true;
    if (!_enabled) return;
    UsageLog._write(
      success: _connected,
      watchSeconds: _clock.elapsed.inSeconds,
      cameraId: cameraId,
      link: _link,
    );
  }
}
