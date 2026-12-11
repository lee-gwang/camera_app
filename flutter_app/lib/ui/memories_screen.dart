import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../memories/memory_store.dart';
import '../native/native_bridge.dart';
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

  Future<void> _deleteClip(MemoryClip clip) async {
    final err = await _memories.deleteClipFromCamera(
      camera: _activeCamera?.info,
      viewerId: _pairing.viewerId(),
      viewerName: _pairing.myName,
      clip: clip,
    );
    if (!mounted) return;
    if (err != null) {
      showToast(context, err);
    } else {
      showToast(context, '기록을 삭제했어요');
    }
  }

  Future<void> _saveToGallery(MemoryClip clip) async {
    final path = _memories.localPathOf(clip.id);
    if (path == null) return;
    final err = await NativeBridge.saveVideoToGallery(path);
    if (!mounted) return;
    if (err != null) {
      showToast(context, err);
      if (err.contains('권한')) {
        unawaited(openAppSettings());
      }
    } else {
      showToast(context, '갤러리에 영상을 저장했어요');
    }
  }

  Future<void> _shareClip(MemoryClip clip) async {
    final path = _memories.localPathOf(clip.id);
    if (path == null) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: 'video/mp4')],
        text: '${clip.cameraName} · ${clip.label.isNotEmpty ? clip.label : CatAnimMode.fromKey(clip.mode).badgeLabel}',
      ),
    );
  }

  Future<void> _openPlayer(MemoryClip clip) async {
    final path = _memories.localPathOf(clip.id);
    if (path == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _MemoryVideoPlayerPage(
          clip: clip,
          filePath: path,
          onSaveToGallery: () => _saveToGallery(clip),
          onShare: () => _shareClip(clip),
        ),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ClipThumbnail(
                    thumbBase64: clip.thumbBase64,
                    downloaded: downloaded,
                    onTap: downloaded ? () => _openPlayer(clip) : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: downloaded ? TossColors.blueSoft : TossColors.tileGray,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                mode.badgeLabel,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: downloaded ? TossColors.blueText : TossColors.ink700,
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (downloaded)
                              const Text(
                                '앱에 저장됨',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: TossColors.green),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          title,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: TossColors.ink900),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_timeLabel(clip.atMs)} · ${clip.cameraName} · ${clip.durationSec}초${sizeText.isNotEmpty ? ' · $sizeText' : ''}',
                          style: const TextStyle(fontSize: 12, color: TossColors.ink500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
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
                Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _openPlayer(clip),
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        label: const Text('앱에서 바로 재생'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _saveToGallery(clip),
                            icon: const Icon(Icons.photo_library_outlined, size: 17),
                            label: const Text('갤러리 저장'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _shareClip(clip),
                            icon: const Icon(Icons.ios_share_rounded, size: 17),
                            label: const Text('공유'),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed: () => _deleteClip(clip),
                          icon: const Icon(Icons.delete_outline_rounded, color: TossColors.ink500),
                          tooltip: '기록 삭제',
                        ),
                      ],
                    ),
                  ],
                )
              else if (canDownload)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _download(clip),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('앱에 영상 받기 (P2P)'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: () => _deleteClip(clip),
                      icon: const Icon(Icons.delete_outline_rounded, color: TossColors.ink500),
                      tooltip: '기록 삭제',
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '다운로드 기간(3일)이 지나 카메라에서 만료되었어요',
                        style: TextStyle(fontSize: 12.5, color: TossColors.ink500),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _deleteClip(clip),
                      icon: const Icon(Icons.delete_outline_rounded, color: TossColors.ink500),
                      tooltip: '기록 삭제',
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClipThumbnail extends StatefulWidget {
  const _ClipThumbnail({
    required this.thumbBase64,
    required this.downloaded,
    this.onTap,
  });

  final String thumbBase64;
  final bool downloaded;
  final VoidCallback? onTap;

  @override
  State<_ClipThumbnail> createState() => _ClipThumbnailState();
}

class _ClipThumbnailState extends State<_ClipThumbnail> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(_ClipThumbnail old) {
    super.didUpdateWidget(old);
    if (old.thumbBase64 != widget.thumbBase64) _decode();
  }

  void _decode() {
    if (widget.thumbBase64.isEmpty) {
      _bytes = null;
      return;
    }
    try {
      _bytes = base64Decode(widget.thumbBase64);
    } catch (_) {
      _bytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 80,
        height: 60,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_bytes != null)
              Image.memory(_bytes!, fit: BoxFit.cover, gaplessPlayback: true)
            else
              Container(
                color: TossColors.tileGray,
                alignment: Alignment.center,
                child: const Icon(Icons.videocam_rounded, size: 24, color: TossColors.ink300),
              ),
            if (widget.downloaded)
              Center(
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: Color(0x99000000),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.play_arrow_rounded, size: 18, color: Colors.white),
                ),
              ),
          ],
        ),
      ),
    );
    if (widget.onTap == null) return child;
    return GestureDetector(onTap: widget.onTap, child: child);
  }
}

class _MemoryVideoPlayerPage extends StatefulWidget {
  const _MemoryVideoPlayerPage({
    required this.clip,
    required this.filePath,
    required this.onSaveToGallery,
    required this.onShare,
  });

  final MemoryClip clip;
  final String filePath;
  final Future<void> Function() onSaveToGallery;
  final Future<void> Function() onShare;

  @override
  State<_MemoryVideoPlayerPage> createState() => _MemoryVideoPlayerPageState();
}

class _MemoryVideoPlayerPageState extends State<_MemoryVideoPlayerPage> {
  late final VideoPlayerController _controller;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.filePath));
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(true);
      await _controller.play();
      if (mounted) setState(() => _ready = true);
    } catch (e) {
      if (mounted) setState(() => _error = '영상을 재생할 수 없어요: $e');
    }
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.clip.label.isNotEmpty
        ? widget.clip.label
        : CatAnimMode.fromKey(widget.clip.mode).badgeLabel;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            onPressed: widget.onSaveToGallery,
            icon: const Icon(Icons.photo_library_outlined),
            tooltip: '갤러리 저장',
          ),
          IconButton(
            onPressed: widget.onShare,
            icon: const Icon(Icons.ios_share_rounded),
            tooltip: '공유',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      )
                    : !_ready
                        ? const CircularProgressIndicator(color: Colors.white)
                        : GestureDetector(
                            onTap: () {
                              if (_controller.value.isPlaying) {
                                _controller.pause();
                              } else {
                                _controller.play();
                              }
                            },
                            child: AspectRatio(
                              aspectRatio: _controller.value.aspectRatio > 0
                                  ? _controller.value.aspectRatio
                                  : 16 / 9,
                              child: VideoPlayer(_controller),
                            ),
                          ),
              ),
            ),
            if (_ready)
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: _controller,
                builder: (context, value, _) {
                  final dur = value.duration;
                  final pos = value.position;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    child: Column(
                      children: [
                        VideoProgressIndicator(
                          _controller,
                          allowScrubbing: true,
                          colors: const VideoProgressColors(
                            playedColor: Color(0xFF3182F6),
                            bufferedColor: Colors.white30,
                            backgroundColor: Colors.white12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            IconButton(
                              onPressed: () {
                                if (value.isPlaying) {
                                  _controller.pause();
                                } else {
                                  _controller.play();
                                }
                              },
                              icon: Icon(
                                value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                            Text(
                              '${_fmt(pos)} / ${_fmt(dur)}',
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                            const Spacer(),
                            FilledButton.tonalIcon(
                              onPressed: widget.onSaveToGallery,
                              icon: const Icon(Icons.photo_library_outlined, size: 17),
                              label: const Text('갤러리 저장'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: widget.onShare,
                              icon: const Icon(Icons.ios_share_rounded, size: 17),
                              label: const Text('공유'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
