import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../core/i18n.dart';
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
        SnackBar(
          content: Text(
            tr('Не удалось загрузить обои: $error', 'Could not load wallpaper: $error'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance =
        ref.watch(appearanceProvider).value ?? const AppearanceState();
    final accent = appearance.accent;
    final customPath = appearance.customWallpaperPath;
    final scheme = Theme.of(context).colorScheme;
    final controller = ref.read(appearanceProvider.notifier);
    final textPercent = (appearance.textScale * 100).round();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: tr('Назад', 'Back'),
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(tr('Оформление', 'Appearance')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _Preview(
            accent: accent,
            wallpaperId: appearance.wallpaper,
            customWallpaper: appearance.hasCustomWallpaper ? customPath : null,
            radius: appearance.radius,
            materialYou: appearance.isMaterialYou,
          ),
          const SizedBox(height: 18),
          _AppearanceSection(
            icon: Icons.palette_outlined,
            title: tr('Тема', 'Theme'),
            description: tr(
              'Начните с готового образа или соберите свой: стиль и главный цвет.',
              'Start from a ready-made look or build your own: style and main colour.',
            ),
            children: [
              _SubLabel(tr('Готовые образы', 'Ready-made looks')),
              const SizedBox(height: 10),
              SizedBox(
                height: 96,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: themePresets.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final preset = themePresets[index];
                    final selected =
                        appearance.themeStyle == preset.style &&
                        appearance.accentHex.toUpperCase() ==
                            preset.accentHex.toUpperCase() &&
                        (appearance.radius - preset.radius).abs() < 0.5;
                    return _ThemePresetCard(
                      preset: preset,
                      selected: selected,
                      onTap: () => controller.applyPreset(preset),
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),
              _SubLabel(tr('Стиль', 'Style')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _StyleCard(
                      title: 'Flash Dark',
                      subtitle: tr('Классический тёмный', 'Classic dark'),
                      selected: !appearance.isMaterialYou,
                      color: FlashColors.bg,
                      dotColor: accent,
                      onTap: () => controller.setThemeStyle('dark'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StyleCard(
                      title: 'Material You',
                      subtitle: tr('Мягкая палитра M3', 'Soft M3 palette'),
                      selected: appearance.isMaterialYou,
                      color: scheme.surfaceContainerHigh,
                      dotColor: scheme.primary,
                      onTap: () => controller.setThemeStyle('material_you'),
                    ),
                  ),
                ],
              ),
              if (appearance.isMaterialYou) ...[
                const SizedBox(height: 8),
                Text(
                  tr(
                    'Material You подстраивает все цвета под главный: спокойные тональные поверхности, мягкие акценты, крупные скругления и кнопки-пилюли.',
                    'Material You derives every colour from the main one: calm tonal surfaces, soft accents, large radii and pill-shaped buttons.',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              _SubLabel(tr('Главный цвет', 'Main colour')),
              const SizedBox(height: 12),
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
                      onTap: () => controller.setAccent(preset.hex),
                    ),
                  _CustomAccentSwatch(
                    hex: appearance.accentHex,
                    selected: !accentPresets.any(
                      (preset) =>
                          preset.hex.toUpperCase() ==
                          appearance.accentHex.toUpperCase(),
                    ),
                    onTap: () async {
                      final picked = await showDialog<String>(
                        context: context,
                        builder: (_) => _CustomColorDialog(
                          initialHex: appearance.accentHex,
                        ),
                      );
                      if (picked != null) await controller.setAccent(picked);
                    },
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _AppearanceSection(
            icon: Icons.rounded_corner_rounded,
            title: tr('Форма', 'Shape'),
            description: tr(
              'Насколько скруглёнными будут карточки, сообщения, поля и кнопки. Больше — мягче, меньше — строже.',
              'How rounded cards, messages, fields and buttons look. More means softer, less means sharper.',
            ),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _SubLabel(tr('Скругления', 'Corner radius')),
                  ),
                  Text(
                    '${appearance.radius.round()} px',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
              Slider(
                value: appearance.radius.clamp(0, 28).toDouble(),
                min: 0,
                max: 28,
                divisions: 28,
                label: '${appearance.radius.round()} px',
                onChanged: (value) => controller.setRadius(value),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final value in const [0.0, 8.0, 16.0, 24.0, 28.0])
                    ChoiceChip(
                      label: Text(
                        value == 0
                            ? tr('Острые', 'Sharp')
                            : '${value.round()} px',
                      ),
                      selected: (appearance.radius - value).abs() < 0.5,
                      onSelected: (_) => controller.setRadius(value),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _AppearanceSection(
            icon: Icons.chat_bubble_outline_rounded,
            title: tr('Слова статусов', 'Status words'),
            description: tr(
              'Чем заменить «в сети» и «был(а)». Напишите что угодно — эти слова видны только у вас.',
              'What to show instead of “online” and “last seen”. Type anything — these words are shown only on your device.',
            ),
            children: [
              TextFormField(
                initialValue: appearance.onlineLabel,
                maxLength: 40,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: tr('Вместо «В сети»', 'Instead of “Online”'),
                  hintText: tr('В сети', 'Online'),
                  counterText: '',
                ),
                onChanged: (value) => controller.setOnlineLabel(value),
              ),
              const SizedBox(height: 10),
              TextFormField(
                initialValue: appearance.awayLabel,
                maxLength: 40,
                decoration: InputDecoration(
                  labelText: tr('Вместо «Был(а)»', 'Instead of “Last seen”'),
                  hintText: tr('Был(а)', 'Last seen'),
                  counterText: '',
                ),
                onChanged: (value) => controller.setAwayLabel(value),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _AppearanceSection(
            icon: Icons.wallpaper_rounded,
            title: tr('Фон приложения', 'App background'),
            description: tr(
              'Один фон для всего приложения: чаты, настройки, профиль. Обычный, в цвет акцента или своя картинка.',
              'One background for the whole app: chats, settings, profile. Plain, accent-tinted or your own picture.',
            ),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _WallpaperOption(
                      label: tr('Обычный', 'Plain'),
                      selected: appearance.wallpaper == 'default',
                      onTap: () => controller.setWallpaper('default'),
                      child: ColoredBox(
                        color: appearance.isMaterialYou
                            ? scheme.surface
                            : FlashColors.bg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _WallpaperOption(
                      label: tr('В цвет акцента', 'Accent tint'),
                      selected: appearance.wallpaper == 'accent',
                      onTap: () => controller.setWallpaper('accent'),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: accentWallpaperColors(accent),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _WallpaperOption(
                      label: tr('Свои обои', 'Custom'),
                      selected: appearance.hasCustomWallpaper,
                      onTap: () => _pickWallpaper(context, ref),
                      imagePath: customPath,
                      child: const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
              if (customPath != null && customPath.isNotEmpty) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      await controller.removeCustomWallpaper();
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(
                      tr('Удалить свою картинку', 'Remove custom picture'),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          _AppearanceSection(
            icon: Icons.format_size_rounded,
            title: tr('Размер текста', 'Text size'),
            description: tr(
              'Размер шрифта сообщений и подписей во всём приложении.',
              'Font size of messages and labels across the app.',
            ),
            children: [
              Row(
                children: [
                  Expanded(child: _SubLabel(tr('Масштаб текста', 'Text scale'))),
                  Text(
                    '$textPercent%',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(
                    'A',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: appearance.textScale.clamp(0.85, 1.35).toDouble(),
                      min: 0.85,
                      max: 1.35,
                      divisions: 10,
                      label: '$textPercent%',
                      onChanged: (value) =>
                          controller.setTextScale((value * 20).round() / 20),
                    ),
                  ),
                  Text(
                    'A',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _AppearanceSection(
            icon: Icons.ac_unit_rounded,
            title: tr('Снег', 'Snow'),
            description: tr(
              'Новогодний снег идёт с 25 декабря по 5 января. Его можно выключить — снежинки не мешают нажимать на кнопки.',
              'New Year snow falls from December 25 to January 5. You can turn it off — flakes never block taps.',
            ),
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Показывать снег', 'Show snow')),
                subtitle: Text(
                  tr('С 25 декабря по 5 января', 'December 25 – January 5'),
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                value: appearance.snow,
                onChanged: (value) => controller.setSnow(value),
              ),
            ],
          ),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: () => controller.reset(),
            child: Text(tr('Сбросить оформление', 'Reset appearance')),
          ),
        ],
      ),
    );
  }
}

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection({
    required this.icon,
    required this.title,
    required this.description,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular((FlashTheme.radiusOf(context) + 6).clamp(12, 32).toDouble());
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: radius,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 19, color: scheme.onSecondaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _SubLabel extends StatelessWidget {
  const _SubLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _ThemePresetCard extends StatelessWidget {
  const _ThemePresetCard({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final ThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m3 = FlashTheme.isMaterialYou(context);
    final accent = Color(int.parse('FF${preset.accentHex.substring(1)}', radix: 16));
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 132,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: preset.style == 'material_you' || m3
              ? scheme.surfaceContainerHigh
              : FlashColors.surfaceHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.25),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                  ),
                ),
                const Spacer(),
                Container(
                  width: 34,
                  height: 20,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(preset.radius.clamp(2, 10)),
                    gradient: LinearGradient(
                      colors: preset.style == 'material_you'
                          ? [accent.withValues(alpha: 0.85), scheme.surface]
                          : [FlashColors.bg, accent],
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              AppLang.isEn ? preset.enName : preset.ruName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.color,
    required this.dotColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final Color color;
  final Color dotColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.25),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 34,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(selected ? 12 : 8),
                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
              ),
              alignment: Alignment.center,
              child: Container(
                width: 32,
                height: 10,
                decoration: BoxDecoration(color: dotColor, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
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
    final scheme = Theme.of(context).colorScheme;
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
                color: selected ? scheme.onSurface : Colors.transparent,
                width: 2.5,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
                        blurRadius: 10,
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
              color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _WallpaperOption extends StatelessWidget {
  const _WallpaperOption({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.imagePath,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final String? imagePath;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final path = imagePath;
    final file = path == null || path.isEmpty ? null : File(path);
    final hasImage = file != null && file.existsSync();
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            height: 96,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(
                (FlashTheme.radiusOf(context) + 2).clamp(10, 24).toDouble(),
              ),
              border: Border.all(
                color: selected
                    ? scheme.primary
                    : scheme.outlineVariant.withValues(alpha: 0.25),
                width: selected ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasImage)
                  Image.file(file, fit: BoxFit.cover, cacheWidth: 320)
                else
                  child,
                if (!hasImage && imagePath == null)
                  Center(
                    child: Icon(
                      Icons.add_photo_alternate_rounded,
                      color: scheme.onSurfaceVariant,
                      size: 26,
                    ),
                  ),
                if (selected)
                  const Positioned(
                    right: 6,
                    top: 6,
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomAccentSwatch extends StatelessWidget {
  const _CustomAccentSwatch({
    required this.hex,
    required this.selected,
    required this.onTap,
  });

  final String hex;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final custom = normalizeHexColor(hex) ?? '#FF2D6F';
    final color = Color(int.parse('FF${custom.substring(1)}', radix: 16));
    return Tooltip(
      message: tr('Свой цвет', 'Custom colour'),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: selected
                ? null
                : const SweepGradient(
                    colors: [
                      Color(0xFFFF3B30),
                      Color(0xFFFFCC00),
                      Color(0xFF34C759),
                      Color(0xFF32ADE6),
                      Color(0xFF5856D6),
                      Color(0xFFFF2D95),
                      Color(0xFFFF3B30),
                    ],
                  ),
            color: selected ? color : null,
            border: Border.all(
              color: selected
                  ? scheme.onSurface
                  : scheme.outlineVariant.withValues(alpha: 0.5),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Center(
            child: Container(
              width: selected ? 20 : 28,
              height: selected ? 20 : 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected
                    ? Colors.white
                    : scheme.surface.withValues(alpha: 0.88),
              ),
              child: Icon(
                selected ? Icons.check_rounded : Icons.colorize_rounded,
                size: 16,
                color: Colors.black,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact HSV colour picker: hue bar + saturation / brightness sliders and
/// a hex field, so any accent colour can be chosen.
class _CustomColorDialog extends StatefulWidget {
  const _CustomColorDialog({required this.initialHex});

  final String initialHex;

  @override
  State<_CustomColorDialog> createState() => _CustomColorDialogState();
}

class _CustomColorDialogState extends State<_CustomColorDialog> {
  late HSVColor _hsv;
  late final TextEditingController _hexController;

  @override
  void initState() {
    super.initState();
    final hex = normalizeHexColor(widget.initialHex) ?? '#FF2D6F';
    _hsv = HSVColor.fromColor(
      Color(int.parse('FF${hex.substring(1)}', radix: 16)),
    );
    _hexController = TextEditingController(text: _hexOnly(hex));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  String _hexOnly(String value) => value.replaceFirst('#', '').toUpperCase();

  String _hexOf(Color c) {
    int ch(double v) => (v * 255).round().clamp(0, 255);
    final r = ch(c.r).toRadixString(16).padLeft(2, '0');
    final g = ch(c.g).toRadixString(16).padLeft(2, '0');
    final b = ch(c.b).toRadixString(16).padLeft(2, '0');
    return '#$r$g$b'.toUpperCase();
  }

  String get _currentHex => _hexOf(_hsv.toColor());

  void _setHsv(HSVColor value) {
    setState(() => _hsv = value);
    _hexController.text = _hexOnly(_hexOf(value.toColor()));
  }

  void _fromHex(String value) {
    final clean = normalizeHexColor('#${_hexOnly(value)}');
    if (clean == null) return;
    final color = Color(int.parse('FF${clean.substring(1)}', radix: 16));
    final hsv = HSVColor.fromColor(color);
    // Keep the current hue when the user picks black / white / grey.
    final keepHue = hsv.saturation == 0 || hsv.value == 0;
    setState(() {
      _hsv = keepHue ? _hsv.withSaturation(hsv.saturation).withValue(hsv.value) : hsv;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final preview = _hsv.toColor();
    final pureHue = HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor();
    return AlertDialog(
      title: Text(tr('Свой цвет', 'Custom colour')),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: preview,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(tr('Оттенок', 'Hue'), style: const TextStyle(fontSize: 12)),
            SizedBox(
              height: 30,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 12,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                ),
                child: Slider(
                  value: _hsv.hue.clamp(0, 360).toDouble(),
                  min: 0,
                  max: 360,
                  onChanged: (v) => _setHsv(_hsv.withHue(v)),
                  activeColor: pureHue,
                  inactiveColor: pureHue,
                ),
              ),
            ),
            Text(tr('Насыщенность', 'Saturation'), style: const TextStyle(fontSize: 12)),
            SizedBox(
              height: 30,
              child: Slider(
                value: _hsv.saturation.clamp(0, 1).toDouble(),
                onChanged: (v) =>
                    _setHsv(_hsv.withSaturation(v.clamp(0, 1).toDouble())),
                activeColor: preview,
              ),
            ),
            Text(tr('Яркость', 'Brightness'), style: const TextStyle(fontSize: 12)),
            SizedBox(
              height: 30,
              child: Slider(
                value: _hsv.value.clamp(0, 1).toDouble(),
                onChanged: (v) =>
                    _setHsv(_hsv.withValue(v.clamp(0, 1).toDouble())),
                activeColor: preview,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _hexController,
              maxLength: 6,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: tr('HEX', 'HEX'),
                prefixText: '#',
                counterText: '',
                border: const OutlineInputBorder(),
              ),
              onChanged: _fromHex,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('Отмена', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_currentHex),
          child: Text(tr('Готово', 'Done')),
        ),
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.accent,
    required this.wallpaperId,
    required this.customWallpaper,
    required this.radius,
    required this.materialYou,
  });

  final Color accent;
  final String wallpaperId;
  final String? customWallpaper;
  final double radius;
  final bool materialYou;

  @override
  Widget build(BuildContext context) {
    final custom = customWallpaper;
    final customFile = custom == null || custom.isEmpty ? null : File(custom);
    final hasCustom = customFile != null && customFile.existsSync();
    final scheme = Theme.of(context).colorScheme;
    final bgColors = wallpaperId == 'accent'
        ? accentWallpaperColors(accent)
        : [
            materialYou ? scheme.surface : FlashColors.bg,
            materialYou ? scheme.surface : FlashColors.bg,
          ];
    final bubbleRadius = materialYou
        ? radius.clamp(12, 26).toDouble()
        : radius.clamp(6, 20).toDouble();
    final incomingColor = materialYou
        ? scheme.surfaceContainerHighest
        : FlashColors.surfaceHigh;
    final incomingText = materialYou ? scheme.onSurface : FlashColors.textPrimary;
    final outgoingColor = materialYou ? scheme.primaryContainer : accent;
    final outgoingText = materialYou ? scheme.onPrimaryContainer : Colors.white;

    return ClipRRect(
      borderRadius: BorderRadius.circular((radius + 6).clamp(6, 34).toDouble()),
      child: Container(
        height: 190,
        decoration: BoxDecoration(
          gradient: hasCustom
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: bgColors,
                ),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(
            (radius + 6).clamp(6, 34).toDouble(),
          ),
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
                    text: tr(
                      'Привет! Как тебе новый стиль?',
                      'Hi! How do you like the new style?',
                    ),
                    color: incomingColor,
                    textColor: incomingText,
                    radius: bubbleRadius,
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _Bubble(
                      text: tr('Выглядит отлично', 'Looks great'),
                      color: outgoingColor,
                      textColor: outgoingText,
                      radius: bubbleRadius,
                    ),
                  ),
                  const Spacer(),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: outgoingColor,
                        shape: materialYou ? BoxShape.circle : BoxShape.rectangle,
                        borderRadius: materialYou
                            ? null
                            : BorderRadius.circular(radius),
                      ),
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        color: outgoingText,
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
    required this.radius,
  });

  final String text;
  final Color color;
  final Color textColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(text, style: TextStyle(color: textColor, fontSize: 12.5)),
    );
  }
}
