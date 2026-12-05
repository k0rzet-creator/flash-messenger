import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 52,
    this.online = false,
    this.showOnline = false,
    this.borderColor = FlashColors.bg,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final bool online;
  final bool showOnline;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final fallback = _FallbackAvatar(name: name, size: size);
    final avatar = ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: imageUrl == null || imageUrl!.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: imageUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );

    if (!showOnline) return avatar;

    final dotSize = (size * 0.26).clamp(10.0, 18.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          if (online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  color: FlashColors.green,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 2.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FallbackAvatar extends StatelessWidget {
  const _FallbackAvatar({required this.name, required this.size});

  final String name;
  final double size;

  static const _palette = [
    Color(0xFFFF2D6F),
    Color(0xFF9D4EDD),
    Color(0xFF3B82F6),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
  ];

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final letter = trimmed.isEmpty
        ? '?'
        : trimmed.substring(0, 1).toUpperCase();
    final hash = trimmed.codeUnits.fold<int>(0, (sum, unit) => sum + unit);
    final color = _palette[hash % _palette.length];

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, Colors.black, 0.45)!],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.4,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}
