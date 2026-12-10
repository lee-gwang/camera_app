import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../pairing/pair_info.dart';
import 'signaling.dart';

/// 외부망 시그널링 (4단계): Firebase Firestore로 offer/answer를 주고받는다.
/// 규칙은 docs/PROTOCOL.md "4. 외부망 시그널링".
///
/// - 방: `rooms/{sha256("<카메라ID>:<비밀키>") 소문자 hex}` → 비밀키를 아는 뷰어만 방을 찾을 수 있다.
/// - 보는 사람마다 `rooms/{방}/viewers/{뷰어ID}` 문서 하나 (최대 3명이 동시에 볼 수 있다).
/// - 카메라는 viewers 컬렉션을 구독하고 있다가 새 offer가 오면 answer(또는 거절 사유)를 써 준다.
/// - ICE 후보는 SDP 안에 다 넣는다(non-trickle).
abstract final class CloudSignaling {
  static const _rooms = 'rooms';
  static const _viewers = 'viewers';

  /// 뷰어가 answer를 기다리는 최대 시간.
  static const _answerTimeout = Duration(seconds: 20);

  /// 이보다 오래된 offer는 카메라가 무시한다 (카메라가 꺼져 있을 때 쌓인 것).
  static const _offerMaxAgeMs = 60000;

  /// 구독이 오류로 멈추면(예: 규칙 게시 전 권한 거부) 이만큼 뒤 다시 구독한다.
  static const _listenRetry = Duration(seconds: 10);

  /// Firebase가 초기화됐는지 (실패하면 같은 와이파이만 쓴다).
  static bool get isAvailable => Firebase.apps.isNotEmpty;

  static String roomId(PairInfo info) => sha256.convert(utf8.encode('${info.id}:${info.key}')).toString();

  static CollectionReference<Map<String, dynamic>> _viewerCol(PairInfo info) =>
      FirebaseFirestore.instance.collection(_rooms).doc(roomId(info)).collection(_viewers);

  // ---- 카메라 쪽 ----

  /// 방의 뷰어 자리들을 구독하고, 새 offer가 오면 [onOffer]로 answer(또는 거절)를 만들어 써 준다.
  /// 돌려준 함수를 부르면 멈춘다 (키를 바꾸면 새로 시작해야 한다).
  static VoidCallback listenAsCamera(PairInfo info, OfferHandler onOffer) {
    final handled = <String, String>{}; // 뷰어ID → 마지막으로 처리한 offerId
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;
    Timer? retry;
    var stopped = false;

    void subscribe() {
      sub = _viewerCol(info).snapshots().listen(
        (snap) {
          for (final doc in snap.docs) {
            if (doc.metadata.hasPendingWrites) continue;
            final d = doc.data();
            final offerId = d['offerId'] as String?;
            final offer = d['offer'] as String?;
            if (offerId == null || offer == null) continue;
            final at = (d['at'] as num?)?.toInt() ?? 0;
            if (handled[doc.id] == offerId || d['answerFor'] == offerId) continue;
            if (DateTime.now().millisecondsSinceEpoch - at > _offerMaxAgeMs) continue;
            handled[doc.id] = offerId;
            final name = (d['name'] as String?) ?? '';
            final device = (d['device'] as String?) ?? '';
            () async {
              try {
                final reply = await onOffer(ViewerOffer(doc.id, name, offer, device));
                final fields = switch (reply) {
                  AnswerReply(:final sdp, :final cameraName) => {
                      'answer': sdp,
                      'answerFor': offerId,
                      'cameraName': cameraName,
                    },
                  RejectedReply(:final code) => {'error': code, 'answerFor': offerId},
                };
                await doc.reference.update(fields);
              } catch (e) {
                debugPrint('CloudSignaling answer failed: $e');
              }
            }();
          }
        },
        onError: (Object e) {
          debugPrint('CloudSignaling listen failed, retry in 10s: $e');
          sub?.cancel();
          retry?.cancel();
          retry = Timer(_listenRetry, () {
            if (!stopped) subscribe();
          });
        },
      );
    }

    if (FirebaseAuth.instance.currentUser != null) {
      subscribe();
    } else {
      FirebaseAuth.instance.signInAnonymously().then((_) {
        if (!stopped) subscribe();
      }).catchError((Object e) {
        debugPrint('CloudSignaling anonymous auth failed: $e');
        if (!stopped) subscribe();
      });
    }
    return () {
      stopped = true;
      retry?.cancel();
      sub?.cancel();
    };
  }

  // ---- 뷰어 쪽 ----

  /// 내 자리에 offer를 쓰고 카메라의 answer를 기다린다.
  /// 카메라가 꺼져 있으면 [CameraOfflineException], 거절하면 [ViewerRejectedException].
  static Future<ExchangeResult> exchange({
    required PairInfo info,
    required String viewerId,
    required String viewerName,
    required String offer,
    String device = '',
  }) async {
    if (FirebaseAuth.instance.currentUser == null) {
      try {
        await FirebaseAuth.instance.signInAnonymously();
      } catch (e) {
        debugPrint('CloudSignaling viewer auth failed: $e');
      }
    }
    final doc = _viewerCol(info).doc(viewerId);
    final offerId = const Uuid().v4();
    final answer = Completer<ExchangeResult>();
    final sub = doc.snapshots().listen(
      (snap) {
        final d = snap.data();
        if (d == null || d['answerFor'] != offerId || answer.isCompleted) return;
        final rejected = d['error'] as String?;
        if (rejected != null) {
          answer.completeError(ViewerRejectedException(rejected));
        } else if (d['answer'] is String) {
          answer.complete(ExchangeResult(d['answer'] as String, d['cameraName'] as String?));
        }
      },
      onError: (Object e) {
        if (!answer.isCompleted) answer.completeError(e);
      },
    );
    try {
      // set = 문서를 통째로 덮어써서 예전 answer/error를 지운다.
      final fields = <String, Object>{
        'name': viewerName,
        'offer': offer,
        'offerId': offerId,
        'at': DateTime.now().millisecondsSinceEpoch,
      };
      try {
        await doc.set({...fields, 'device': device});
      } on FirebaseException catch (e) {
        // 콘솔 규칙이 아직 device 필드를 모르면 (게시 전) 기기 이름 없이 다시 쓴다.
        if (e.code != 'permission-denied') rethrow;
        await doc.set(fields);
      }
      return await answer.future.timeout(_answerTimeout, onTimeout: () => throw const CameraOfflineException());
    } finally {
      await sub.cancel();
    }
  }

  // ---- 개발자 AI 모드: 실시간 AI 감지 상태 공유 (rooms/{room}/viewers/ai-state-v1) ----

  static const _aiDocId = 'ai-state-v1';

  static Future<void> publishAiState(
    PairInfo info, {
    required bool detected,
    required String mode,
    required String cameraName,
  }) async {
    if (!isAvailable) return;
    if (FirebaseAuth.instance.currentUser == null) {
      try {
        await FirebaseAuth.instance.signInAnonymously();
      } catch (_) {
        return;
      }
    }
    try {
      await _viewerCol(info).doc(_aiDocId).set({
        'name': 'AI',
        'device': detected ? mode : 'none',
        'error': detected ? 'detected' : 'none',
        'cameraName': cameraName.length > 40 ? cameraName.substring(0, 40) : cameraName,
        'at': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      debugPrint('CloudSignaling.publishAiState failed: $e');
    }
  }

  static Stream<({bool detected, String mode, String cameraName, int atMs})?> watchAiState(PairInfo info) {
    if (!isAvailable) return const Stream.empty();
    return _viewerCol(info).doc(_aiDocId).snapshots().map((snap) {
      final d = snap.data();
      if (d == null) return null;
      final atMs = (d['at'] as num?)?.toInt() ?? 0;
      final mode = (d['device'] as String?) ?? 'none';
      final detected = d['error'] == 'detected' && mode != 'none';
      final cam = (d['cameraName'] as String?) ?? info.name;
      return (detected: detected, mode: mode, cameraName: cam, atMs: atMs);
    });
  }
}
