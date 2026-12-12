import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _seenKey = 'flash_splash_seen';

/// One-time animated intro. Shown only on the very first app launch.
class FirstRunSplash extends StatefulWidget {
  const FirstRunSplash({super.key, required this.child});

  final Widget child;

  @override
  State<FirstRunSplash> createState() => _FirstRunSplashState();
}

class _FirstRunSplashState extends State<FirstRunSplash>
    with SingleTickerProviderStateMixin {
  bool _show = false;
  bool _ready = false;
  bool _leaving = false;
  late final AnimationController _controller;
  Timer? _leaveTimer;
  Timer? _doneTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _prepare();
  }

  Future<void> _prepare() async {
    bool seen = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      seen = prefs.getBool(_seenKey) ?? false;
    } catch (_) {}
    if (!mounted) return;
    if (seen) {
      setState(() => _ready = true);
      return;
    }
    setState(() {
      _ready = true;
      _show = true;
    });
    _leaveTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _leaving = true);
    });
    _doneTimer = Timer(const Duration(milliseconds: 2350), () async {
      if (!mounted) return;
      setState(() => _show = false);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_seenKey, true);
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _leaveTimer?.cancel();
    _doneTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return widget.child;
    if (!_show) return widget.child;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 420),
            opacity: _leaving ? 0 : 1,
            child: GestureDetector(
              onTap: () {
                _leaveTimer?.cancel();
                _doneTimer?.cancel();
                setState(() {
                  _leaving = true;
                  _show = false;
                });
              },
              child: Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -0.3),
                    radius: 1.1,
                    colors: [Color(0xFF141416), Color(0xFF070708)],
                  ),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedBuilder(
                        animation: _controller,
                        builder: (context, child) {
                          final t = Curves.easeInOut.transform(_controller.value);
                          return Transform.scale(
                            scale: 0.96 + t * 0.08,
                            child: Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(42),
                                color: Colors.white.withValues(alpha: 0.03),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.1),
                                ),
                              ),
                              child: const Icon(
                                Icons.bolt_rounded,
                                size: 58,
                                color: Colors.white,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 26),
                      const Text(
                        'Flash',
                        style: TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.2,
                          color: Color(0xF0FFFFFF),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'МГНОВЕННЫЕ СООБЩЕНИЯ',
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 3,
                          color: Colors.white38,
                        ),
                      ),
                      const SizedBox(height: 28),
                      const _SplashDots(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SplashDots extends StatefulWidget {
  const _SplashDots();

  @override
  State<_SplashDots> createState() => _SplashDotsState();
}

class _SplashDotsState extends State<_SplashDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final phase = (_controller.value + index * 0.18) % 1;
            final lift = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: 7,
              height: 7,
              transform: Matrix4.translationValues(0, -lift * 6, 0),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.25 + lift * 0.45),
              ),
            );
          }),
        );
      },
    );
  }
}
