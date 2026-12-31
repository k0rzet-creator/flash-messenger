import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// New Year snowfall: active from December 25 to January 5 (inclusive).
bool isSnowSeason([DateTime? now]) {
  final date = now ?? DateTime.now();
  return (date.month == 12 && date.day >= 25) ||
      (date.month == 1 && date.day <= 5);
}

/// Decorative falling snow drawn above the whole app. Never intercepts taps.
class SnowOverlay extends StatefulWidget {
  const SnowOverlay({super.key, required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<SnowOverlay> createState() => _SnowOverlayState();
}

class _SnowOverlayState extends State<SnowOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
    if (widget.enabled) _controller.repeat();
  }

  @override
  void didUpdateWidget(SnowOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.enabled && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => CustomPaint(
                  painter: _SnowPainter(progress: _controller.value),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Flake {
  const _Flake(this.x, this.speed, this.phase, this.radius, this.drift);

  final double x;
  final double speed;
  final double phase;
  final double radius;
  final double drift;
}

class _SnowPainter extends CustomPainter {
  _SnowPainter({required this.progress});

  final double progress;
  static final List<_Flake> _flakes = _buildFlakes();

  static List<_Flake> _buildFlakes() {
    final random = math.Random(2512);
    return List.generate(70, (_) {
      return _Flake(
        random.nextDouble(),
        0.55 + random.nextDouble() * 0.8,
        random.nextDouble(),
        1.0 + random.nextDouble() * 2.6,
        (random.nextDouble() - 0.5) * 0.06,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (final flake in _flakes) {
      final fall = (flake.phase + progress * flake.speed) % 1.0;
      final y = fall * (size.height + 20) - 10;
      final sway = math.sin((progress * 2 * math.pi * 2) + flake.phase * 12) *
          size.width *
          flake.drift;
      final x = (flake.x * size.width + sway) % size.width;
      final edge = fall < 0.08 ? fall / 0.08 : (fall > 0.9 ? (1 - fall) / 0.1 : 1.0);
      final alpha = (0.35 + flake.radius / 5) * edge.clamp(0.0, 1.0);
      paint.color = Colors.white.withValues(alpha: alpha.clamp(0.0, 0.85));
      canvas.drawCircle(Offset(x, y), flake.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
