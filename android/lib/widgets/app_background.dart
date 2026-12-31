import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../state/appearance_controller.dart';
import 'snow_overlay.dart';

/// Single app-wide background layer: plain app background, accent-tinted
/// background or the user's own picture. Snow lives here too, so it is only
/// ever visible in the background and never on top of the interface.
class AppBackground extends ConsumerWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance =
        ref.watch(appearanceProvider).value ?? const AppearanceState();
    final bgColor = FlashTheme.backgroundOf(context);
    final path = appearance.customWallpaperPath;
    final customFile = appearance.hasCustomWallpaper &&
            path != null &&
            path.isNotEmpty
        ? File(path)
        : null;
    final hasImage = customFile != null && customFile.existsSync();
    final snow = isSnowSeason() && appearance.snow;

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: bgColor),
        if (hasImage)
          Image.file(
            customFile,
            fit: BoxFit.cover,
            cacheWidth: 1440,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          )
        else if (appearance.hasAccentWallpaper)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: accentWallpaperColors(appearance.accent),
              ),
            ),
          ),
        if (hasImage)
          const ColoredBox(color: Color(0x4D000000)),
        if (snow) const Positioned.fill(child: SnowLayer()),
        child,
      ],
    );
  }
}
