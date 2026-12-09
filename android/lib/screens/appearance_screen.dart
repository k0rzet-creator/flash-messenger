import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../core/theme.dart';
import '../state/appearance_controller.dart';

class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  Future<void> _pickWallpaper(BuildContext context, WidgetRef ref) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 88,
      );
      if (picked == null) return;
      final dir = await getApplicationSupportDirectory();
      final target = File(
        '${dir.path}/chat_wallpaper_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await File(picked.path).copy(target.path);
      final previous = ref
          .read(appearanceProvider)
          .value
          ?.customWallpaperPath;
      await ref
          .read(appearanceProvider.notifier)
          .setCustomWallpaper(target.path);
      if (previous != null && previous.isNotEmpty && previous != target.path) {
        try {
          await File(previous).delete();
        } catch (_) {}
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить обои: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance =
        ref.watch(appearanceProvider).value ?? const AppearanceState();
    final accent = appearance.accent;
    final customPath = appearance.customWallpaperPath;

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
          _Preview(
            accent: accent,
            wallpaper: appearance.wallpaperPreset,
            customWallpaper: appearance.hasCustomWallpaper ? customPath : null,
          ),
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
          Row(
            children: [
              const Expanded(child: _SectionLabel('Обои чата')),
              TextButton.icon(
                onPressed: () => _pickWallpaper(context, ref),
                icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
                label: Text(customPath == null ? 'Свои' : 'Заменить'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [
              _CustomWallpaperTile(
                imagePath: customPath,
                selected: appearance.hasCustomWallpaper,
                onTap: () => _pickWallpaper(context, ref),
              ),
              for (final preset in wallpaperPresets)
                _WallpaperTile(
                  preset: preset,
                  selected:
                      !appearance.hasCustomWallpaper &&
                      preset.id == appearance.wallpaper,
                  onTap: () => ref
                      .read(appearanceProvider.notifier)
                      .setWallpaper(preset.id),
                ),
            ],
          ),
          if (customPath != null && customPath.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    ref.read(appearanceProvider.notifier).removeCustomWallpaper(),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Удалить свои обои'),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const _SectionLabel('Размер текста'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in const [
                (label: 'Мелкий', value: 0.9),
                (label: 'Обычный', value: 1.0),
                (label: 'Крупный', value: 1.12),
                (label: 'Очень крупный', value: 1.25),
              ])
                ChoiceChip(
                  label: Text(option.label),
                  selected: (appearance.textScale - option.value).abs() < 0.01,
                  onSelected: (_) => ref
                      .read(appearanceProvider.notifier)
                      .setTextScale(option.value),
                ),
            ],
          ),
          const SizedBox(height: 26),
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
    return _WallpaperFrame(
      selected: selected,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: preset.colors,
          ),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.all(8),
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
      ),
    );
  }
}

class _CustomWallpaperTile extends StatelessWidget {
  const _CustomWallpaperTile({
    required this.imagePath,
    required this.selected,
    required this.onTap,
  });

  final String? imagePath;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    final file = path == null || path.isEmpty ? null : File(path);
    if (file == null || !file.existsSync()) {
      return _WallpaperFrame(
        selected: selected,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.add_photo_alternate_rounded,
              color: FlashColors.textSecondary,
              size: 26,
            ),
            const SizedBox(height: 6),
            const Text(
              'Свои обои',
              style: TextStyle(
                fontSize: 11,
                color: FlashColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    return _WallpaperFrame(
      selected: selected,
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(file, fit: BoxFit.cover, cacheWidth: 360),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0x99000000)],
              ),
            ),
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'Свои',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WallpaperFrame extends StatelessWidget {
  const _WallpaperFrame({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? Colors.white : FlashColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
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
  const _Preview({
    required this.accent,
    required this.wallpaper,
    required this.customWallpaper,
  });

  final Color accent;
  final WallpaperPreset wallpaper;
  final String? customWallpaper;

  @override
  Widget build(BuildContext context) {
    final custom = customWallpaper;
    final customFile = custom == null || custom.isEmpty ? null : File(custom);
    final hasCustom = customFile != null && customFile.existsSync();

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        height: 190,
        decoration: BoxDecoration(
          gradient: hasCustom
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: wallpaper.colors,
                ),
          border: Border.all(color: FlashColors.border),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasCustom)
              Image.file(customFile, fit: BoxFit.cover, cacheWidth: 800)
            else
              const SizedBox.shrink(),
            if (hasCustom)
              const DecoratedBox(
                decoration: BoxDecoration(color: Color(0x59000000)),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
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
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_upward_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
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
