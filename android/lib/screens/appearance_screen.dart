import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../state/appearance_controller.dart';

class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance =
        ref.watch(appearanceProvider).value ?? const AppearanceState();
    final accent = appearance.accent;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Назад',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Оформление'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          _Preview(accent: accent, wallpaper: appearance.wallpaperPreset),
          const SizedBox(height: 24),
          const _SectionLabel('Акцентный цвет'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final preset in accentPresets)
                _AccentSwatch(
                  preset: preset,
                  selected:
                      preset.hex.toUpperCase() ==
                      appearance.accentHex.toUpperCase(),
                  onTap: () => ref
                      .read(appearanceProvider.notifier)
                      .setAccent(preset.hex),
                ),
            ],
          ),
          const SizedBox(height: 26),
          const _SectionLabel('Обои чата'),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [
              for (final preset in wallpaperPresets)
                _WallpaperTile(
                  preset: preset,
                  selected: preset.id == appearance.wallpaper,
                  onTap: () => ref
                      .read(appearanceProvider.notifier)
                      .setWallpaper(preset.id),
                ),
            ],
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: () => ref.read(appearanceProvider.notifier).reset(),
            child: const Text('Сбросить оформление'),
          ),
        ],
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final AccentPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(int.parse('FF${preset.hex.substring(1)}', radix: 16));
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? Colors.white : Colors.transparent,
                width: 2.5,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.5),
                        blurRadius: 12,
                      ),
                    ]
                  : null,
            ),
            child: selected
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 22)
                : null,
          ),
          const SizedBox(height: 5),
          Text(
            preset.name,
            style: TextStyle(
              fontSize: 11,
              color: selected
                  ? FlashColors.textPrimary
                  : FlashColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _WallpaperTile extends StatelessWidget {
  const _WallpaperTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final WallpaperPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: preset.colors,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? Colors.white : FlashColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              top: 8,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Text(
                  preset.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                  ),
                ),
              ),
            ),
            if (selected)
              const Positioned(
                right: 7,
                top: 7,
                child: Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.accent, required this.wallpaper});

  final Color accent;
  final WallpaperPreset wallpaper;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 190,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: wallpaper.colors,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: FlashColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Bubble(
            text: 'Привет! Как тебе новый стиль?',
            color: FlashColors.surfaceHigh,
            textColor: FlashColors.textPrimary,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: _Bubble(
              text: 'Выглядит отлично',
              color: accent,
              textColor: Colors.white,
            ),
          ),
          const Spacer(),
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              child: const Icon(
                Icons.arrow_upward_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.text,
    required this.color,
    required this.textColor,
  });

  final String text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(text, style: TextStyle(color: textColor, fontSize: 12.5)),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: FlashColors.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }
}
