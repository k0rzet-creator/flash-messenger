import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../services/api_client.dart';

class MediaViewerItem {
  const MediaViewerItem({
    required this.fileId,
    required this.isVideo,
    this.name,
  });

  final String fileId;
  final bool isVideo;
  final String? name;
}

/// Полноэкранный просмотр фото и видео с листанием влево/вправо.
class MediaViewerScreen extends StatefulWidget {
  const MediaViewerScreen({
    super.key,
    required this.api,
    required this.items,
    required this.initialIndex,
  });

  final ApiClient api;
  final List<MediaViewerItem> items;
  final int initialIndex;

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  late final PageController _controller;
  final Map<String, Future<Uint8List>> _cache = {};
  final Map<String, VideoPlayerController> _videos = {};
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.items.length - 1);
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    for (final controller in _videos.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<Uint8List> _bytes(String fileId) =>
      _cache.putIfAbsent(fileId, () => widget.api.downloadFile(fileId));

  Future<void> _saveCurrent() async {
    final item = widget.items[_index];
    if (item.isVideo) {
      await _saveVideo(item);
      return;
    }
    try {
      final bytes = await _bytes(item.fileId);
      await Gal.putImageBytes(bytes, album: 'Flash', name: 'flash_${item.fileId}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Фото сохранено в галерею')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось сохранить: $error')));
    }
  }

  Future<void> _saveVideo(MediaViewerItem item) async {
    try {
      final bytes = await _bytes(item.fileId);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/flash_${item.fileId}.mp4');
      await file.writeAsBytes(bytes, flush: true);
      await Gal.putVideo(file.path, album: 'Flash');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Видео сохранено в галерею')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось сохранить: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.35),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Закрыть',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
        title: Text(
          widget.items.length > 1
              ? '${_index + 1} из ${widget.items.length}'
              : (item.name ?? (item.isVideo ? 'Видео' : 'Фото')),
          style: const TextStyle(fontSize: 15, color: Colors.white),
        ),
        actions: [
          IconButton(
            tooltip: 'Сохранить',
            onPressed: _saveCurrent,
            icon: const Icon(
              Icons.download_for_offline_outlined,
              color: Colors.white,
            ),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.items.length,
        onPageChanged: (value) => setState(() => _index = value),
        itemBuilder: (context, index) {
          final page = widget.items[index];
          if (page.isVideo) {
            final controller = _videos.putIfAbsent(
              page.fileId,
              () => VideoPlayerController.networkUrl(
                Uri.parse(widget.api.fileUrl(page.fileId)),
                httpHeaders: widget.api.fileHeaders,
              ),
            );
            return _VideoPage(
              key: ValueKey(page.fileId),
              controller: controller,
            );
          }
          return _ImagePage(
            key: ValueKey(page.fileId),
            future: _bytes(page.fileId),
          );
        },
      ),
    );
  }
}

class _ImagePage extends StatelessWidget {
  const _ImagePage({super.key, required this.future});

  final Future<Uint8List> future;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }
        if (snapshot.hasError || snapshot.data == null) {
          return const Center(
            child: Text(
              'Не удалось загрузить изображение',
              style: TextStyle(color: Colors.white70),
            ),
          );
        }
        return InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(
            child: Image.memory(
              snapshot.data!,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
        );
      },
    );
  }
}

class _VideoPage extends StatefulWidget {
  const _VideoPage({super.key, required this.controller});

  final VideoPlayerController controller;

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final controller = widget.controller;
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted) return;
      setState(() => _ready = true);
      await controller.play();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  void _toggle() {
    final controller = widget.controller;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Не удалось воспроизвести видео\n$_error',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
        ),
      );
    }
    if (!_ready) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    final controller = widget.controller;
    return GestureDetector(
      onTap: _toggle,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio == 0
                  ? 16 / 9
                  : controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          ),
          if (!controller.value.isPlaying)
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                size: 40,
                color: Colors.white,
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              colors: const VideoProgressColors(
                playedColor: Color(0xFFFF2D6F),
                bufferedColor: Colors.white30,
                backgroundColor: Colors.white12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
