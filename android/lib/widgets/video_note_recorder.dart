import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';

class VideoNoteResult {
  const VideoNoteResult(this.path, this.durationMs);

  final String path;
  final int durationMs;
}

/// Full-screen round video message recorder (Telegram-style "кружок"):
/// round camera preview in the centre, flash / flip-camera buttons below it
/// and a big record button at the bottom.
class VideoNoteRecorderPage extends StatefulWidget {
  const VideoNoteRecorderPage({super.key});

  @override
  State<VideoNoteRecorderPage> createState() => _VideoNoteRecorderPageState();
}

class _VideoNoteRecorderPageState extends State<VideoNoteRecorderPage> {
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;
  CameraController? _controller;
  FlashMode _flash = FlashMode.off;
  bool _initializing = true;
  bool _recording = false;
  String? _error;
  int _seconds = 0;
  Timer? _timer;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _initializing = false;
          _error = tr('Камера не найдена', 'No camera found');
        });
        return;
      }
      _cameras = cameras;
      final front = cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _cameraIndex = front >= 0 ? front : 0;
      await _openCamera();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _openCamera() async {
    final previous = _controller;
    _controller = null;
    try {
      await previous?.dispose();
    } catch (_) {}
    final controller = CameraController(
      _cameras[_cameraIndex],
      ResolutionPreset.medium,
      enableAudio: true,
    );
    try {
      await controller.initialize();
      try {
        await controller.setFlashMode(_flash);
      } catch (_) {}
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initializing = false;
        _error = null;
      });
    } catch (error) {
      try {
        await controller.dispose();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _flip() async {
    if (_recording || _cameras.length < 2) return;
    setState(() => _initializing = true);
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    _flash = FlashMode.off;
    await _openCamera();
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null || _recording) return;
    final next = _flash == FlashMode.torch ? FlashMode.off : FlashMode.torch;
    try {
      await controller.setFlashMode(next);
      if (!mounted) return;
      setState(() => _flash = next);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Вспышка недоступна', 'Flash is not available'),
          ),
        ),
      );
    }
  }

  Future<void> _toggleRecord() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (!_recording) {
      try {
        await controller.startVideoRecording();
        if (!mounted) return;
        setState(() {
          _recording = true;
          _seconds = 0;
          _startedAt = DateTime.now();
        });
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted) return;
          setState(() => _seconds += 1);
          if (_seconds >= 60) _stopAndSend();
        });
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('Не удалось начать запись: $error', 'Could not start recording: $error'),
            ),
          ),
        );
      }
      return;
    }
    await _stopAndSend();
  }

  Future<void> _stopAndSend() async {
    final controller = _controller;
    if (controller == null || !_recording) return;
    _timer?.cancel();
    _timer = null;
    final startedAt = _startedAt ?? DateTime.now();
    setState(() => _recording = false);
    try {
      final file = await controller.stopVideoRecording();
      final durationMs = DateTime.now().difference(startedAt).inMilliseconds;
      if (!mounted) return;
      if (durationMs < 800) {
        try {
          await File(file.path).delete();
        } catch (_) {}
        setState(() {
          _seconds = 0;
          _startedAt = null;
        });
        return;
      }
      Navigator.of(context).pop(VideoNoteResult(file.path, durationMs));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _seconds = 0;
        _startedAt = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Не удалось сохранить видео: $error', 'Could not save video: $error'),
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      Future<void>(() async {
        try {
          if (controller.value.isRecordingVideo) {
            await controller.stopVideoRecording();
          }
        } catch (_) {}
        try {
          await controller.dispose();
        } catch (_) {}
      });
    }
    super.dispose();
  }

  String get _clock {
    final s = _seconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller != null &&
        controller.value.isInitialized &&
        !_initializing;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                tooltip: tr('Закрыть', 'Close'),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              )
            else
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 270,
                      height: 270,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF15151A),
                        border: Border.all(
                          color: _recording
                              ? const Color(0xFFFF4D4D)
                              : Colors.white24,
                          width: 2,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ready
                          ? _RoundPreview(controller: controller)
                          : const Center(
                              child: CircularProgressIndicator(
                                color: Colors.white70,
                              ),
                            ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _recording
                          ? _clock
                          : tr('Нажмите, чтобы записать кружок', 'Tap to record a video message'),
                      style: TextStyle(
                        color: _recording
                            ? const Color(0xFFFF6B6B)
                            : Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _RoundTool(
                          icon: _flash == FlashMode.torch
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                          active: _flash == FlashMode.torch,
                          tooltip: tr('Вспышка', 'Flash'),
                          onTap: _recording ? null : _toggleFlash,
                        ),
                        const SizedBox(width: 22),
                        _RoundTool(
                          icon: Icons.cameraswitch_rounded,
                          tooltip: tr('Сменить камеру', 'Flip camera'),
                          onTap: _recording || _cameras.length < 2
                              ? null
                              : _flip,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 30),
                child: GestureDetector(
                  onTap: ready ? _toggleRecord : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.transparent,
                      border: Border.all(color: Colors.white, width: 4),
                    ),
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: _recording ? 28 : 58,
                        height: _recording ? 28 : 58,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF3B3B),
                          borderRadius: BorderRadius.circular(
                            _recording ? 7 : 999,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Camera preview cropped and centred into a square/circle.
class _RoundPreview extends StatelessWidget {
  const _RoundPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final preview = controller.value.previewSize;
    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    final aspect = preview == null
        ? 1.0
        : (isPortrait ? preview.height / preview.width : preview.width / preview.height);
    return ClipRect(
      child: OverflowBox(
        maxWidth: 600,
        maxHeight: 600,
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: 270 * (aspect == 0 ? 1 : aspect),
            height: 270,
            child: CameraPreview(controller),
          ),
        ),
      ),
    );
  }
}

class _RoundTool extends StatelessWidget {
  const _RoundTool({
    required this.icon,
    required this.tooltip,
    this.active = false,
    this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? const Color(0xFFFFD54F)
                : Colors.white.withValues(alpha: 0.12),
          ),
          child: Icon(
            icon,
            size: 22,
            color: active ? Colors.black : Colors.white,
          ),
        ),
      ),
    );
  }
}
