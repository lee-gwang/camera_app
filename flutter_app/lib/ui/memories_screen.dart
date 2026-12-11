import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../memories/memory_store.dart';
import '../pairing/pair_info.dart';
import '../pairing/pairing_store.dart';
import 'cat_scene.dart';
import 'common.dart';
import 'toss_design.dart';

/// 추억 탭: 최근 3일간의 AI 행동 클립 목록을 날짜별 1문서로 조회하고,
/// 사용자가 선택한 영상만 카메라 폰에서 WebRTC DataChannel(P2P)로 받아 앱 내부에 저장한다.
class MemoriesScreen extends StatefulWidget {
  const MemoriesScreen({super.key});

  @override
  State<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends State<MemoriesScreen> {
  final _memories = MemoryStore.instance;
  final _pairing = PairingStore.instance;
  late String _selectedDay = MemoryStore.recentDayKeys().first;

  @override
  void initState() {
    super.initState();
    _pairing.addListener(_onPairingChanged);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _pairing.removeListener(_onPairingChanged);
    super.dispose();
  }

  void _onPairingChanged() {
    if (mounted) unawaited(_refresh());
  }

  SavedCamera? get _activeCamera =>
      _pairing.cameras.where((c) => c.id == _pairing.selectedId).firstOrNull ?? _pairing.cameras.firstOrNull;

  Future<void> _refresh() async {
    await _memories.loadRecentFromCamera(
      camera: _activeCamera?.info,
      viewerId: _pairing.viewerId(),
      viewerName: _pairing.myName,
    );
  }

  String _dayChipLabel(int index, String dayKey) {
    final parts = dayKey.split('-');
    final md = parts.length == 3 ? '${int.parse(parts[1])}/${int.parse(parts[2])}' : dayKey;
    return switch (index) {
      0 => '오늘 ($md)',
      1 => '어제 ($md)',
      _ => '2일 전 ($md)',
    };
  }

  String _timeLabel(int atMs) {
    if (atMs <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(atMs);
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.hour < 12 ? '오전' : '오후'} $h:$m';
  }

  String _sizeLabel(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)}MB';
    return '${(bytes / 1024).round()}KB';
  }

  Future<void> _download(MemoryClip clip) async {
    final cam = _activeCamera;
    if (cam == null) {
      showToast(context, '먼저 홈에서 카메라를 연동해 주세요');
      return;
    }
    final err = await _memories.downloadClip(
      camera: cam.info,
      viewerId: _pairing.viewerId(),
      viewerName: _pairing.myName,
      clip: clip,
    );
    if (!mounted) return;
    if (err != null) {
      showToast(context, err);
    } else {
      showToast(context, '앱에 영상을 저장했어요');
    }
  }

  Future<void> _shareOrSave(MemoryClip clip) async {
    final path = _memories.localPathOf(clip.id);
    if (path == null) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path)],
        text: '${clip.cameraName} · ${clip.label.isNotEmpty ? clip.label : CatAnimMode.fromKey(clip.mode).badgeLabel}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = MemoryStore.recentDayKeys();
    return Scaffold(
      backgroundColor: TossColors.pageBg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([_memories, _pairing]),
          builder: (context, _) {
            final cam = _activeCamera;
            final clips = _memories.clipsForDay(_selectedDay);
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '추억',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: TossColors.ink900,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _memories.loading ? null : _refresh,
                        icon: const Icon(Icons.refresh_rounded, color: TossColors.ink600),
                        tooltip: '새로고침',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '최근 3일간의 행동 클립을 카메라에서 직접(P2P) 불러와 앱에 저장할 수 있어요. 원하면 갤러리로 따로 내보낼 수 있어요.',
                    style: TextStyle(fontSize: 13, color: TossColors.ink500),
                  ),
                  if (_memories.lastError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _memories.lastError!,
                      style: const TextStyle(fontSize: 12.5, color: TossColors.ink500),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < days.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: _selectedDay == days[i],
                              label: Text(_dayChipLabel(i, days[i])),
                              onSelected: (_) => setState(() => _selectedDay = days[i]),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (cam == null)
                    _emptyCard(
                      '연동된 카메라가 없어요',
                      '홈 탭에서 카메라 폰을 연동하면 감지된 행동 영상이 날짜별로 모여요.',
                    )
                  else if (_memories.loading && clips.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (clips.isEmpty)
                    _emptyCard(
                      '이 날짜에 기록된 추억이 없어요',
                      '고양이 행동 변화가 감지되면 10초 클립이 카메라에 저장되고 여기에 목록이 올라와요.',
                    )
                  else
                    for (final clip in clips) _buildClipCard(clip),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _emptyCard(String title, String body) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: Column(
            children: [
              const Icon(Icons.video_library_outlined, size: 42, color: TossColors.ink300),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: TossColors.ink900),
              ),
              const SizedBox(height: 6),
              Text(
                body,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: TossColors.ink500, height: 1.45),
              ),
            ],
          ),
        ),
      );

  Widget _buildClipCard(MemoryClip clip) {
    final mode = CatAnimMode.fromKey(clip.mode);
    final downloaded = _memories.isDownloaded(clip.id);
    final progress = _memories.downloadProgress[clip.id];
    final canDownload = MemoryStore.isWithinDownloadWindow(clip.day);
    final title = clip.label.isNotEmpty ? clip.label : mode.badgeLabel;
    final sizeText = _sizeLabel(clip.sizeBytes);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: downloaded ? TossColors.blueSoft : TossColors.tileGray,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      mode.badgeLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: downloaded ? TossColors.blueText : TossColors.ink700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: TossColors.ink900),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (downloaded)
                    const Text(
                      '앱에 저장됨',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: TossColors.green),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${_timeLabel(clip.atMs)} · ${clip.cameraName} · ${clip.durationSec}초${sizeText.isNotEmpty ? ' · $sizeText' : ''}',
                style: const TextStyle(fontSize: 12.5, color: TossColors.ink500),
              ),
              const SizedBox(height: 12),
              if (progress != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(value: progress),
                    const SizedBox(height: 6),
                    Text(
                      '카메라에서 직접 받는 중… ${(progress * 100).round()}%',
                      style: const TextStyle(fontSize: 12, color: TossColors.ink500),
                    ),
                  ],
                )
              else if (downloaded)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _shareOrSave(clip),
                        icon: const Icon(Icons.save_alt_rounded, size: 18),
                        label: const Text('갤러리 저장 · 공유'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => _memories.deleteLocalClip(clip),
                      child: const Text('삭제'),
                    ),
                  ],
                )
              else if (canDownload)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _download(clip),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('앱에 영상 받기 (P2P)'),
                  ),
                )
              else
                const Text(
                  '다운로드 기간(3일)이 지나 카메라에서 만료되었어요',
                  style: TextStyle(fontSize: 12.5, color: TossColors.ink500),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
