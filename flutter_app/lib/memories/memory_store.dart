import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../native/native_bridge.dart';
import '../pairing/pair_info.dart';
import '../rtc/cloud_signaling.dart';
import '../rtc/rtc.dart';

/// 이벤트 발생 시 카메라 폰에 저장되는 짧은 행동 영상 클립 메타데이터.
class MemoryClip {
  const MemoryClip({
    required this.id,
    required this.day,
    required this.atMs,
    required this.mode,
    required this.label,
    required this.cameraName,
    this.durationSec = 10,
    this.sizeBytes = 0,
    this.thumbBase64 = '',
  });

  factory MemoryClip.fromJson(Map<String, dynamic> j) => MemoryClip(
        id: (j['id'] as String?) ?? '',
        day: (j['day'] as String?) ?? '',
        atMs: (j['at'] as num?)?.toInt() ?? 0,
        mode: (j['mode'] as String?) ?? 'play',
        label: (j['label'] as String?) ?? '',
        cameraName: (j['cam'] as String?) ?? '거실',
        durationSec: (j['dur'] as num?)?.toInt() ?? 10,
        sizeBytes: (j['sz'] as num?)?.toInt() ?? 0,
        thumbBase64: (j['th'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'day': day,
        'at': atMs,
        'mode': mode,
        'label': label,
        'cam': cameraName,
        'dur': durationSec,
        'sz': sizeBytes,
        if (thumbBase64.isNotEmpty) 'th': thumbBase64,
      };

  final String id;
  final String day; // yyyy-MM-dd
  final int atMs;
  final String mode;
  final String label;
  final String cameraName;
  final int durationSec;
  final int sizeBytes;
  final String thumbBase64;
}

/// 추억(이벤트 영상 클립) 저장소 — 방법 B (Firestore 목록 저장 0회, WebRTC DataChannel P2P 전용).
///
/// - 카메라 폰: 최근 3일치 MP4 클립 + `index.json` 목록을 공기계 내부에만 저장 (Firestore 쓰기 0회).
/// - 뷰어 폰: '추억' 탭에서 카메라와 WebRTC DataChannel 1회 연결로 최근 3일치 목록을 한꺼번에 조회하고,
///   선택한 클립만 P2P로 받아 앱 내부 전용 폴더에 저장한다.
class MemoryStore extends ChangeNotifier {
  MemoryStore._();
  static final instance = MemoryStore._();

  /// 카메라에서 다운로드 가능한 보관 기간 (3일).
  static const retentionDays = 3;

  /// 하루 최대 클립 목록 보관 개수.
  static const maxClipsPerDay = 60;

  /// 공기계(카메라 폰) 로컬 클립 최대 총 용량 (300MB 초과 시 가장 오래된 클립부터 자동 삭제).
  static const maxCameraStorageBytes = 300 * 1024 * 1024;

  String? _baseDir;

  /// 날짜별(`yyyy-MM-dd`) 클립 목록 캐시 (카메라 P2P 응답 + 로컬 다운로드분 병합).
  final Map<String, List<MemoryClip>> _clipsByDay = {};

  /// 현재 다운로드 중인 클립 ID → 진행률(0.0 ~ 1.0).
  final Map<String, double> downloadProgress = {};

  /// 로컬(앱 내부)에 다운로드 완료된 클립 ID → 파일 경로.
  final Map<String, String> _localPaths = {};

  bool loading = false;
  String? lastError;

  static String dayKeyOf(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  /// 최근 3일 날짜 키 목록 (오늘, 어제, 2일 전).
  static List<String> recentDayKeys() {
    final now = DateTime.now();
    return [
      for (var i = 0; i < retentionDays; i++) dayKeyOf(now.subtract(Duration(days: i))),
    ];
  }

  static bool isWithinDownloadWindow(String dayKey) {
    return recentDayKeys().contains(dayKey);
  }

  Future<String> _ensureBaseDir() async {
    if (_baseDir != null) return _baseDir!;
    final nativeDir = await NativeBridge.getAppFilesDir();
    final root = (nativeDir != null && nativeDir.isNotEmpty) ? nativeDir : Directory.systemTemp.path;
    final dir = Directory('$root/memories');
    if (!await dir.exists()) await dir.create(recursive: true);
    _baseDir = dir.path;
    return _baseDir!;
  }

  /// 카메라 폰: 클립 MP4 저장 경로 (`<filesDir>/memories/camera/<day>/<id>.mp4`).
  Future<File> cameraClipFile(String dayKey, String clipId) async {
    final base = await _ensureBaseDir();
    final dir = Directory('$base/camera/$dayKey');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/$clipId.mp4');
  }

  Future<File> _cameraIndexFile(String dayKey) async {
    final base = await _ensureBaseDir();
    final dir = Directory('$base/camera/$dayKey');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/index.json');
  }

  /// 뷰어 폰: 앱 내부 저장소 경로 (`<filesDir>/memories/viewer/<day>/<id>.mp4`).
  Future<File> viewerClipFile(String dayKey, String clipId) async {
    final base = await _ensureBaseDir();
    final dir = Directory('$base/viewer/$dayKey');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/$clipId.mp4');
  }

  Future<File> _viewerMetaFile(String dayKey, String clipId) async {
    final base = await _ensureBaseDir();
    final dir = Directory('$base/viewer/$dayKey');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/$clipId.json');
  }

  /// 카메라 폰: 3일 지난 로컬 클립 폴더를 자동 삭제하고,
  /// 전체 용량이 [maxCameraStorageBytes](300MB)를 초과하면 가장 오래된 파일부터 순차 삭제한다.
  Future<void> pruneOldCameraClips() async {
    try {
      final base = await _ensureBaseDir();
      final camDir = Directory('$base/camera');
      if (!await camDir.exists()) return;
      final keep = recentDayKeys().toSet();
      await for (final entity in camDir.list()) {
        if (entity is Directory) {
          final name = entity.path.split(Platform.pathSeparator).last;
          if (!keep.contains(name)) {
            await entity.delete(recursive: true);
          }
        }
      }
      await _enforceCameraStorageLimit(camDir);
    } catch (e) {
      debugPrint('MemoryStore.pruneOldCameraClips failed: $e');
    }
  }

  /// 공기계 로컬 클립 총 용량이 [maxCameraStorageBytes]를 넘으면 가장 오래된 MP4부터 삭제하고 index.json도 동기화한다.
  Future<void> _enforceCameraStorageLimit(Directory camDir) async {
    final entries = <({File file, String day, String id, int modifiedMs, int size})>[];
    var totalBytes = 0;

    await for (final dayEntity in camDir.list()) {
      if (dayEntity is! Directory) continue;
      final dayKey = dayEntity.path.split(Platform.pathSeparator).last;
      await for (final f in dayEntity.list()) {
        if (f is File && f.path.endsWith('.mp4')) {
          final stat = await f.stat();
          final name = f.path.split(Platform.pathSeparator).last;
          final id = name.substring(0, name.length - 4);
          totalBytes += stat.size;
          entries.add((
            file: f,
            day: dayKey,
            id: id,
            modifiedMs: stat.modified.millisecondsSinceEpoch,
            size: stat.size,
          ));
        }
      }
    }

    if (totalBytes <= maxCameraStorageBytes) return;

    // 가장 오래된 파일부터 정렬하여 한도 아래로 내려올 때까지 삭제
    entries.sort((a, b) => a.modifiedMs.compareTo(b.modifiedMs));
    final removedByDay = <String, Set<String>>{};
    for (final e in entries) {
      if (totalBytes <= maxCameraStorageBytes) break;
      try {
        await e.file.delete();
        totalBytes -= e.size;
        (removedByDay[e.day] ??= <String>{}).add(e.id);
      } catch (_) {}
    }

    // 삭제된 클립은 해당 날짜 index.json에서도 제거
    for (final entry in removedByDay.entries) {
      final clips = await readCameraDayClips(entry.key);
      final filtered = clips.where((c) => !entry.value.contains(c.id)).toList();
      final idxFile = await _cameraIndexFile(entry.key);
      await idxFile.writeAsString(jsonEncode(filtered.map((e) => e.toJson()).toList()));
    }
  }

  /// 카메라 폰: 녹화 완료된 클립 메타데이터를 공기계 로컬 `index.json`에만 기록한다 (Firestore 쓰기 0회).
  Future<void> registerCameraClip(MemoryClip clip) async {
    try {
      final existing = await readCameraDayClips(clip.day);
      final list = List<MemoryClip>.of(existing);
      list.removeWhere((c) => c.id == clip.id);
      list.insert(0, clip);
      if (list.length > maxClipsPerDay) {
        list.removeRange(maxClipsPerDay, list.length);
      }
      final idxFile = await _cameraIndexFile(clip.day);
      await idxFile.writeAsString(jsonEncode(list.map((e) => e.toJson()).toList()));
      await pruneOldCameraClips();
    } catch (e) {
      debugPrint('MemoryStore.registerCameraClip failed: $e');
    }
  }

  /// 카메라 폰: 특정 클립의 로컬 MP4 파일과 `index.json` 항목을 삭제한다.
  Future<bool> deleteCameraClip(String dayKey, String clipId) async {
    if (dayKey.isEmpty || clipId.isEmpty) return false;
    try {
      final file = await cameraClipFile(dayKey, clipId);
      if (await file.exists()) await file.delete();
      final existing = await readCameraDayClips(dayKey);
      final filtered = existing.where((c) => c.id != clipId).toList();
      final idxFile = await _cameraIndexFile(dayKey);
      await idxFile.writeAsString(jsonEncode(filtered.map((e) => e.toJson()).toList()));
      return true;
    } catch (e) {
      debugPrint('MemoryStore.deleteCameraClip failed: $e');
      return false;
    }
  }

  /// 카메라 폰: 특정 날짜의 로컬 `index.json` 클립 목록을 읽는다.
  Future<List<MemoryClip>> readCameraDayClips(String dayKey) async {
    try {
      final idxFile = await _cameraIndexFile(dayKey);
      if (!await idxFile.exists()) return const [];
      final raw = await idxFile.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>) MemoryClip.fromJson(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// 카메라 폰: 최근 3일치 클립 목록 전체를 맵으로 반환 (DataChannel `clip_list` 응답용).
  Future<Map<String, List<Map<String, dynamic>>>> readRecentCameraClipsJson() async {
    final out = <String, List<Map<String, dynamic>>>{};
    for (final day in recentDayKeys()) {
      final clips = await readCameraDayClips(day);
      out[day] = clips.map((e) => e.toJson()).toList();
    }
    return out;
  }

  /// 뷰어 폰: 카메라 폰과 WebRTC DataChannel 1회 연결로 최근 3일치 목록 전체를 받아온다 (Firestore 목록 읽기 0회).
  /// 카메라가 꺼져 있어도 이미 폰에 다운로드해 둔 영상은 그대로 표시된다.
  Future<void> loadRecentFromCamera({
    required PairInfo? camera,
    required String viewerId,
    required String viewerName,
  }) async {
    loading = true;
    lastError = null;
    notifyListeners();

    final days = recentDayKeys();
    final localByDay = <String, List<MemoryClip>>{};
    for (final day in days) {
      localByDay[day] = await _scanLocalDay(day);
    }

    if (camera == null) {
      for (final day in days) {
        _clipsByDay[day] = localByDay[day] ?? const [];
      }
      loading = false;
      notifyListeners();
      return;
    }

    RTCPeerConnection? pc;
    RTCDataChannel? dc;
    try {
      pc = await createPeerConnection(Rtc.config);
      dc = await pc.createDataChannel('catcam-clip-list', RTCDataChannelInit()..ordered = true);

      final done = Completer<Map<String, List<MemoryClip>>?>();
      dc.onDataChannelState = (state) {
        if (state == RTCDataChannelState.RTCDataChannelOpen) {
          dc?.send(RTCDataChannelMessage(jsonEncode({'type': 'clip_list'})));
        } else if (state == RTCDataChannelState.RTCDataChannelClosed && !done.isCompleted) {
          done.complete(null);
        }
      };
      dc.onMessage = (msg) {
        if (done.isCompleted || msg.isBinary) return;
        try {
          final map = jsonDecode(msg.text);
          if (map is! Map<String, dynamic> || map['type'] != 'clip_list_res') return;
          final rawDays = map['days'];
          final parsed = <String, List<MemoryClip>>{};
          if (rawDays is Map) {
            for (final entry in rawDays.entries) {
              final dayKey = entry.key.toString();
              final val = entry.value;
              parsed[dayKey] = [
                if (val is List)
                  for (final item in val)
                    if (item is Map<String, dynamic>) MemoryClip.fromJson(item),
              ];
            }
          }
          done.complete(parsed);
        } catch (_) {}
      };

      final gathered = Rtc.watchGathering(pc);
      await pc.setLocalDescription(await pc.createOffer());
      final offerSdp = await Rtc.localSdpAfterGathering(pc, gathered);

      final res = await CloudSignaling.exchange(
        info: camera,
        viewerId: '$viewerId-dc',
        viewerName: viewerName,
        offer: offerSdp,
        device: 'ClipList',
      );
      await pc.setRemoteDescription(RTCSessionDescription(res.answer, 'answer'));

      final remote = await done.future.timeout(const Duration(seconds: 12), onTimeout: () => null);
      if (remote == null) {
        lastError = '카메라가 꺼져 있거나 연결할 수 없어 저장된 영상만 표시해요';
      }
      for (final day in days) {
        _clipsByDay[day] = _mergeClips(remote?[day] ?? const [], localByDay[day] ?? const []);
      }
    } catch (_) {
      lastError = '카메라가 꺼져 있거나 연결할 수 없어 저장된 영상만 표시해요';
      for (final day in days) {
        _clipsByDay[day] = _mergeClips(_clipsByDay[day] ?? const [], localByDay[day] ?? const []);
      }
    } finally {
      try {
        await dc?.close();
        await pc?.close();
      } catch (_) {}
      loading = false;
      notifyListeners();
    }
  }

  List<MemoryClip> _mergeClips(List<MemoryClip> remote, List<MemoryClip> local) {
    final byId = <String, MemoryClip>{};
    for (final c in local) {
      byId[c.id] = c;
    }
    for (final c in remote) {
      byId[c.id] = c;
    }
    final merged = byId.values.toList()..sort((a, b) => b.atMs.compareTo(a.atMs));
    return merged;
  }

  Future<List<MemoryClip>> _scanLocalDay(String dayKey) async {
    final found = <MemoryClip>[];
    try {
      final base = await _ensureBaseDir();
      final dir = Directory('$base/viewer/$dayKey');
      if (!await dir.exists()) return found;
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.mp4')) {
          final name = entity.path.split(Platform.pathSeparator).last;
          final id = name.substring(0, name.length - 4);
          _localPaths[id] = entity.path;
          final metaFile = File('${dir.path}/$id.json');
          if (await metaFile.exists()) {
            try {
              final j = jsonDecode(await metaFile.readAsString());
              if (j is Map<String, dynamic>) {
                found.add(MemoryClip.fromJson(j));
                continue;
              }
            } catch (_) {}
          }
          found.add(MemoryClip(
            id: id,
            day: dayKey,
            atMs: (await entity.lastModified()).millisecondsSinceEpoch,
            mode: 'play',
            label: '저장된 영상',
            cameraName: '카메라',
            sizeBytes: await entity.length(),
          ));
        }
      }
    } catch (_) {}
    return found;
  }

  List<MemoryClip> clipsForDay(String dayKey) => _clipsByDay[dayKey] ?? const [];

  String? localPathOf(String clipId) => _localPaths[clipId];

  bool isDownloaded(String clipId) {
    final p = _localPaths[clipId];
    return p != null && File(p).existsSync();
  }

  Future<void> deleteLocalClip(MemoryClip clip) async {
    final p = _localPaths.remove(clip.id);
    if (p != null) {
      final f = File(p);
      if (await f.exists()) await f.delete();
      final meta = await _viewerMetaFile(clip.day, clip.id);
      if (await meta.exists()) await meta.delete();
    }
    notifyListeners();
  }

  /// 뷰어 폰: 카메라 폰에 저장된 원본 클립과 목록을 WebRTC DataChannel(`clip_delete`)로 삭제하고 로컬 복사본도 함께 지운다.
  Future<String?> deleteClipFromCamera({
    required PairInfo? camera,
    required String viewerId,
    required String viewerName,
    required MemoryClip clip,
  }) async {
    // 내 폰에 받아둔 복사본이 있으면 먼저 지운다.
    await deleteLocalClip(clip);

    if (camera == null) {
      _removeClipFromMemory(clip);
      return null;
    }

    RTCPeerConnection? pc;
    RTCDataChannel? dc;
    try {
      pc = await createPeerConnection(Rtc.config);
      dc = await pc.createDataChannel('catcam-clip', RTCDataChannelInit()..ordered = true);

      final done = Completer<String?>();
      dc.onDataChannelState = (state) {
        if (state == RTCDataChannelState.RTCDataChannelOpen) {
          dc?.send(RTCDataChannelMessage(jsonEncode({
            'type': 'clip_delete',
            'id': clip.id,
            'day': clip.day,
          })));
        } else if (state == RTCDataChannelState.RTCDataChannelClosed && !done.isCompleted) {
          done.complete('카메라 연결이 끊겨 삭제하지 못했어요');
        }
      };

      dc.onMessage = (msg) {
        if (done.isCompleted || msg.isBinary) return;
        try {
          final map = jsonDecode(msg.text) as Map<String, dynamic>;
          final type = map['type'] as String?;
          if (type == 'clip_delete_res') {
            final ok = map['ok'] == true;
            done.complete(ok ? null : '카메라에서 영상을 삭제하지 못했어요');
          } else if (type == 'clip_error') {
            done.complete((map['message'] as String?) ?? '카메라에서 영상을 삭제하지 못했어요');
          }
        } catch (e) {
          if (!done.isCompleted) done.complete('삭제 응답 오류: $e');
        }
      };

      final gathered = Rtc.watchGathering(pc);
      await pc.setLocalDescription(await pc.createOffer());
      final offerSdp = await Rtc.localSdpAfterGathering(pc, gathered);

      final res = await CloudSignaling.exchange(
        info: camera,
        viewerId: '$viewerId-dc',
        viewerName: viewerName,
        offer: offerSdp,
        device: 'ClipDelete',
      );
      await pc.setRemoteDescription(RTCSessionDescription(res.answer, 'answer'));

      final err = await done.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => '카메라 응답이 없어 삭제하지 못했어요',
      );
      if (err == null) {
        _removeClipFromMemory(clip);
      }
      return err;
    } catch (e) {
      return '삭제 실패: $e';
    } finally {
      try {
        await dc?.close();
        await pc?.close();
      } catch (_) {}
    }
  }

  void _removeClipFromMemory(MemoryClip clip) {
    final list = _clipsByDay[clip.day];
    if (list != null) {
      _clipsByDay[clip.day] = list.where((c) => c.id != clip.id).toList();
    }
    notifyListeners();
  }

  /// 뷰어 폰: 선택한 클립 1개만 카메라 폰과 WebRTC DataChannel(P2P)로 연결해 앱 내부 저장소로 다운로드한다.
  Future<String?> downloadClip({
    required PairInfo camera,
    required String viewerId,
    required String viewerName,
    required MemoryClip clip,
  }) async {
    if (!isWithinDownloadWindow(clip.day)) {
      return '다운로드 가능 기간(3일)이 지난 영상이에요';
    }
    if (downloadProgress.containsKey(clip.id)) return null;

    downloadProgress[clip.id] = 0.01;
    notifyListeners();

    RTCPeerConnection? pc;
    RTCDataChannel? dc;
    IOSink? sink;
    File? tmpFile;
    try {
      final targetFile = await viewerClipFile(clip.day, clip.id);
      tmpFile = File('${targetFile.path}.part');
      if (await tmpFile.exists()) await tmpFile.delete();

      pc = await createPeerConnection(Rtc.config);
      dc = await pc.createDataChannel('catcam-clip', RTCDataChannelInit()..ordered = true);

      final done = Completer<String?>();
      var expectedBytes = clip.sizeBytes;
      var receivedBytes = 0;

      dc.onDataChannelState = (state) {
        if (state == RTCDataChannelState.RTCDataChannelOpen) {
          dc?.send(RTCDataChannelMessage(jsonEncode({
            'type': 'clip_get',
            'id': clip.id,
            'day': clip.day,
          })));
        } else if (state == RTCDataChannelState.RTCDataChannelClosed && !done.isCompleted) {
          done.complete('전송 중 연결이 끊겼어요');
        }
      };

      dc.onMessage = (msg) {
        if (done.isCompleted) return;
        try {
          if (msg.isBinary) {
            sink ??= tmpFile!.openWrite();
            sink!.add(msg.binary);
            receivedBytes += msg.binary.length;
            if (expectedBytes > 0) {
              downloadProgress[clip.id] = (receivedBytes / expectedBytes).clamp(0.05, 0.99);
              notifyListeners();
            }
            return;
          }
          final map = jsonDecode(msg.text) as Map<String, dynamic>;
          final type = map['type'] as String?;
          if (type == 'clip_meta') {
            expectedBytes = (map['size'] as num?)?.toInt() ?? expectedBytes;
            sink ??= tmpFile!.openWrite();
          } else if (type == 'clip_chunk') {
            final b64 = map['data'] as String? ?? '';
            if (b64.isNotEmpty) {
              final bytes = base64Decode(b64);
              sink ??= tmpFile!.openWrite();
              sink!.add(bytes);
              receivedBytes += bytes.length;
              if (expectedBytes > 0) {
                downloadProgress[clip.id] = (receivedBytes / expectedBytes).clamp(0.05, 0.99);
                notifyListeners();
              }
            }
          } else if (type == 'clip_done') {
            done.complete(null);
          } else if (type == 'clip_error') {
            done.complete((map['message'] as String?) ?? '카메라에서 영상을 찾지 못했어요');
          }
        } catch (e) {
          if (!done.isCompleted) done.complete('수신 오류: $e');
        }
      };

      final gathered = Rtc.watchGathering(pc);
      await pc.setLocalDescription(await pc.createOffer());
      final offerSdp = await Rtc.localSdpAfterGathering(pc, gathered);

      final res = await CloudSignaling.exchange(
        info: camera,
        viewerId: '$viewerId-dc',
        viewerName: viewerName,
        offer: offerSdp,
        device: 'ClipDownload',
      );
      await pc.setRemoteDescription(RTCSessionDescription(res.answer, 'answer'));

      final err = await done.future.timeout(
        const Duration(seconds: 45),
        onTimeout: () => '다운로드 시간이 초과되었어요 (카메라 연결을 확인해 주세요)',
      );
      await sink?.flush();
      await sink?.close();
      sink = null;

      if (err != null) {
        if (await tmpFile.exists()) await tmpFile.delete();
        return err;
      }
      if (receivedBytes <= 0) {
        if (await tmpFile.exists()) await tmpFile.delete();
        return '수신된 영상 데이터가 비어 있어요';
      }
      if (await targetFile.exists()) await targetFile.delete();
      await tmpFile.rename(targetFile.path);
      final metaFile = await _viewerMetaFile(clip.day, clip.id);
      await metaFile.writeAsString(jsonEncode(clip.toJson()));
      _localPaths[clip.id] = targetFile.path;
      return null;
    } catch (e) {
      try {
        await sink?.close();
        if (tmpFile != null && await tmpFile.exists()) await tmpFile.delete();
      } catch (_) {}
      return '다운로드 실패: $e';
    } finally {
      downloadProgress.remove(clip.id);
      try {
        await dc?.close();
        await pc?.close();
      } catch (_) {}
      notifyListeners();
    }
  }
}
