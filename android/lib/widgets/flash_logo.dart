import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class FlashLogo extends StatelessWidget {
  const FlashLogo({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            FlashColors.accentHover,
            FlashColors.accent,
            Color(0xFFB0144C),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: FlashColors.accent.withValues(alpha: 0.35),
            blurRadius: size * 0.45,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: Icon(Icons.bolt_rounded, size: size * 0.62, color: Colors.white),
    );
  }
}

class FlashWordmark extends StatelessWidget {
  const FlashWordmark({super.key, this.fontSize = 26});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Text(
      'FLASH',
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        letterSpacing: fontSize * 0.18,
        color: FlashColors.textPrimary,
        height: 1,
      ),
    );
  }
}
