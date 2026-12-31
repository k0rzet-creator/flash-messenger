import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/i18n.dart';

class AccentPreset {
  const AccentPreset(this.name, this.hex);

  final String name;
  final String hex;
}

const accentPresets = <AccentPreset>[
  AccentPreset('Flash', '#FF2D6F'),
  AccentPreset('Material You', '#6750A4'),
  AccentPreset('Ocean', '#2D8CFF'),
  AccentPreset('Emerald', '#22C55E'),
  AccentPreset('Violet', '#8B5CF6'),
  AccentPreset('Sunset', '#F97316'),
  AccentPreset('Gold', '#EAB308'),
  AccentPreset('Малина', '#E11D48'),
  AccentPreset('Лаванда', '#A78BFA'),
  AccentPreset('Лёд', '#22D3EE'),
  AccentPreset('Коралл', '#FB7185'),
  AccentPreset('Лайм', '#84CC16'),
  AccentPreset('Индиго', '#6366F1'),
];

/// Curated complete looks: theme style + accent + corner radius + wallpaper.
class ThemePreset {
  const ThemePreset(
    this.id,
    this.ruName,
    this.enName,
    this.style,
    this.accentHex,
    this.radius,
    this.wallpaper,
  );

  final String id;
  final String ruName;
  final String enName;
  final String style;
  final String accentHex;
  final double radius;
  final String wallpaper;
}

const themePresets = <ThemePreset>[
  ThemePreset('classic', 'Flash', 'Flash', 'dark', '#FF2D6F', 16, 'default'),
  ThemePreset(
    'material_you',
    'Material You',
    'Material You',
    'material_you',
    '#6750A4',
    26,
    'default',
  ),
  ThemePreset(
    'material_you_flash',
    'Material You · Flash',
    'Material You · Flash',
    'material_you',
    '#FF2D6F',
    26,
    'default',
  ),
  ThemePreset('neon', 'Неон', 'Neon', 'dark', '#22D3EE', 22, 'midnight'),
  ThemePreset('wine', 'Вино', 'Wine', 'dark', '#E11D48', 12, 'rose'),
  ThemePreset('graphite', 'Графит', 'Graphite', 'dark', '#A1A1AA', 4, 'graphite'),
];

class WallpaperPreset {
  const WallpaperPreset(this.id, this.name, this.colors);

  final String id;
  final String name;
  final List<Color> colors;
}

const wallpaperPresets = <WallpaperPreset>[
  WallpaperPreset('default', 'Без обоев', [
    Color(0xFF050505),
    Color(0xFF050505),
  ]),
  WallpaperPreset('midnight', 'Полночь', [
    Color(0xFF07111F),
    Color(0xFF13233D),
    Color(0xFF050505),
  ]),
  WallpaperPreset('sunset', 'Закат', [
    Color(0xFF24101C),
    Color(0xFF3A1720),
    Color(0xFF050505),
  ]),
  WallpaperPreset('forest', 'Лес', [
    Color(0xFF071712),
    Color(0xFF10271E),
    Color(0xFF050505),
  ]),
  WallpaperPreset('ocean', 'Океан', [
    Color(0xFF061A22),
    Color(0xFF0B3040),
    Color(0xFF050505),
  ]),
  WallpaperPreset('violet', 'Сирень', [
    Color(0xFF160B24),
    Color(0xFF29113D),
    Color(0xFF050505),
  ]),
  WallpaperPreset('plum', 'Сливки', [
    Color(0xFF1A1020),
    Color(0xFF2B1533),
    Color(0xFF050505),
  ]),
  WallpaperPreset('graphite', 'Графит', [
    Color(0xFF151515),
    Color(0xFF232326),
    Color(0xFF050505),
  ]),
  WallpaperPreset('aurora', 'Аврора', [
    Color(0xFF071B1A),
    Color(0xFF0C3A34),
    Color(0xFF050505),
  ]),
  WallpaperPreset('rose', 'Роза', [
    Color(0xFF2A0E1A),
    Color(0xFF4A1226),
    Color(0xFF050505),
  ]),
  WallpaperPreset('coffee', 'Кофе', [
    Color(0xFF1A120B),
    Color(0xFF2E2115),
    Color(0xFF050505),
  ]),
  WallpaperPreset('steel', 'Сталь', [
    Color(0xFF0E1318),
    Color(0xFF1B2733),
    Color(0xFF050505),
  ]),
];

const _unset = Object();

class AppearanceState {
  const AppearanceState({
    this.accentHex = '#FF2D6F',
    this.wallpaper = 'default',
    this.customWallpaperPath,
    this.textScale = 1,
    this.themeStyle = 'dark',
    this.radius = 16,
    this.onlineLabel = '',
    this.awayLabel = '',
    this.language = 'ru',
    this.snow = true,
  });

  final String accentHex;
  final String wallpaper;
  final String? customWallpaperPath;
  final double textScale;

  /// `dark` (classic Flash) or `material_you` (Material 3 tonal palette).
  final String themeStyle;

  /// Corner radius for cards, inputs, buttons, bubbles and sheets (0..28 px).
  final double radius;

  /// User-defined words shown instead of "online" / "last seen".
  final String onlineLabel;
  final String awayLabel;
  final String language;

  /// New Year snow (Dec 25 – Jan 5). Can be turned off in appearance settings.
  final bool snow;

  bool get isMaterialYou => themeStyle == 'material_you';
  bool get isEnglish => language == 'en';

  Color get accent {
    final hex = accentHex.replaceFirst('#', '');
    return Color(int.parse('FF$hex', radix: 16));
  }

  WallpaperPreset get wallpaperPreset => wallpaperPresets.firstWhere(
    (preset) => preset.id == wallpaper,
    orElse: () => wallpaperPresets.first,
  );

  bool get hasCustomWallpaper {
    final path = customWallpaperPath;
    return wallpaper == 'custom' && path != null && path.isNotEmpty;
  }

  /// Effective "online" word: user text or localized default.
  String onlineText(String ru, String en) {
    final custom = onlineLabel.trim();
    if (custom.isNotEmpty) return custom;
    return language == 'en' ? en : ru;
  }

  /// Effective "last seen" prefix: user text or localized default.
  String awayText(String ru, String en) {
    final custom = awayLabel.trim();
    if (custom.isNotEmpty) return custom;
    return language == 'en' ? en : ru;
  }

  AppearanceState copyWith({
    String? accentHex,
    String? wallpaper,
    Object? customWallpaperPath = _unset,
    double? textScale,
    String? themeStyle,
    double? radius,
    String? onlineLabel,
    String? awayLabel,
    String? language,
    bool? snow,
  }) {
    return AppearanceState(
      accentHex: accentHex ?? this.accentHex,
      wallpaper: wallpaper ?? this.wallpaper,
      customWallpaperPath: identical(customWallpaperPath, _unset)
          ? this.customWallpaperPath
          : customWallpaperPath as String?,
      textScale: textScale ?? this.textScale,
      themeStyle: themeStyle ?? this.themeStyle,
      radius: radius ?? this.radius,
      onlineLabel: onlineLabel ?? this.onlineLabel,
      awayLabel: awayLabel ?? this.awayLabel,
      language: language ?? this.language,
      snow: snow ?? this.snow,
    );
  }
}

final appearanceProvider =
    AsyncNotifierProvider<AppearanceController, AppearanceState>(
      AppearanceController.new,
    );

class AppearanceController extends AsyncNotifier<AppearanceState> {
  static const _accentKey = 'flash.appearance.accent';
  static const _wallpaperKey = 'flash.appearance.wallpaper';
  static const _wallpaperImageKey = 'flash.appearance.wallpaper_image';
  static const _textScaleKey = 'flash.appearance.text_scale';
  static const _themeStyleKey = 'flash.appearance.theme_style';
  static const _radiusKey = 'flash.appearance.radius';
  static const _onlineLabelKey = 'flash.appearance.online_label';
  static const _awayLabelKey = 'flash.appearance.away_label';
  static const _languageKey = 'flash.appearance.language';
  static const _snowKey = 'flash.appearance.snow';

  @override
  Future<AppearanceState> build() async {
    final prefs = await SharedPreferences.getInstance();
    final scale = prefs.getDouble(_textScaleKey) ?? 1;
    final path = prefs.getString(_wallpaperImageKey);
    final language = prefs.getString(_languageKey) == 'en' ? 'en' : 'ru';
    AppLang.set(language);
    return AppearanceState(
      accentHex: prefs.getString(_accentKey) ?? '#FF2D6F',
      wallpaper: prefs.getString(_wallpaperKey) ?? 'default',
      customWallpaperPath: path == null || path.isEmpty ? null : path,
      textScale: scale.clamp(0.85, 1.35),
      themeStyle: prefs.getString(_themeStyleKey) == 'material_you'
          ? 'material_you'
          : 'dark',
      radius: (prefs.getDouble(_radiusKey) ?? 16).clamp(0, 28).toDouble(),
      onlineLabel: prefs.getString(_onlineLabelKey) ?? '',
      awayLabel: prefs.getString(_awayLabelKey) ?? '',
      language: language,
      snow: prefs.getBool(_snowKey) ?? true,
    );
  }

  Future<void> setSnow(bool value) async {
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(snow: value));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_snowKey, value);
  }

  Future<void> _save(String key, Object value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is String) {
      if (value.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, value);
      }
    } else if (value is double) {
      await prefs.setDouble(key, value);
    }
  }

  Future<void> setAccent(String hex) async {
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(accentHex: hex));
    await _save(_accentKey, hex);
  }

  Future<void> setThemeStyle(String style) async {
    final current = state.value ?? const AppearanceState();
    final value = style == 'material_you' ? 'material_you' : 'dark';
    state = AsyncData(current.copyWith(themeStyle: value));
    await _save(_themeStyleKey, value == 'dark' ? '' : value);
  }

  Future<void> setRadius(double radius) async {
    final value = radius.clamp(0, 28).toDouble();
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(radius: value));
    await _save(_radiusKey, value);
  }

  Future<void> setOnlineLabel(String value) async {
    final clean = value.trim().length > 40 ? value.trim().substring(0, 40) : value.trim();
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(onlineLabel: clean));
    await _save(_onlineLabelKey, clean);
  }

  Future<void> setAwayLabel(String value) async {
    final clean = value.trim().length > 40 ? value.trim().substring(0, 40) : value.trim();
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(awayLabel: clean));
    await _save(_awayLabelKey, clean);
  }

  Future<void> setLanguage(String value) async {
    final lang = value == 'en' ? 'en' : 'ru';
    AppLang.set(lang);
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(language: lang));
    await _save(_languageKey, lang == 'ru' ? '' : lang);
  }

  Future<void> applyPreset(ThemePreset preset) async {
    final current = state.value ?? const AppearanceState();
    state = AsyncData(
      current.copyWith(
        accentHex: preset.accentHex,
        themeStyle: preset.style,
        radius: preset.radius,
        wallpaper: preset.wallpaper,
        customWallpaperPath: null,
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accentKey, preset.accentHex);
    await prefs.setDouble(_radiusKey, preset.radius);
    await prefs.setString(_wallpaperKey, preset.wallpaper);
    if (preset.style == 'dark') {
      await prefs.remove(_themeStyleKey);
    } else {
      await prefs.setString(_themeStyleKey, preset.style);
    }
  }

  Future<void> setWallpaper(String id) async {
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(wallpaper: id));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_wallpaperKey, id);
  }

  Future<void> setCustomWallpaper(String path) async {
    final current = state.value ?? const AppearanceState();
    state = AsyncData(
      current.copyWith(wallpaper: 'custom', customWallpaperPath: path),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_wallpaperImageKey, path);
    await prefs.setString(_wallpaperKey, 'custom');
  }

  Future<void> removeCustomWallpaper() async {
    final current = state.value ?? const AppearanceState();
    final previous = current.customWallpaperPath;
    state = AsyncData(
      current.copyWith(
        wallpaper: 'default',
        customWallpaperPath: null,
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_wallpaperImageKey);
    await prefs.setString(_wallpaperKey, 'default');
    if (previous != null && previous.isNotEmpty) {
      try {
        await File(previous).delete();
      } catch (_) {}
    }
  }

  Future<void> setTextScale(double scale) async {
    final value = scale.clamp(0.85, 1.35).toDouble();
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(textScale: value));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_textScaleKey, value);
  }

  Future<void> reset() async {
    final current = state.value;
    final path = current?.customWallpaperPath;
    state = AsyncData(
      AppearanceState(
        language: current?.language ?? 'ru',
        snow: current?.snow ?? true,
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accentKey);
    await prefs.remove(_wallpaperKey);
    await prefs.remove(_wallpaperImageKey);
    await prefs.remove(_textScaleKey);
    await prefs.remove(_themeStyleKey);
    await prefs.remove(_radiusKey);
    await prefs.remove(_onlineLabelKey);
    await prefs.remove(_awayLabelKey);
    await prefs.remove(_snowKey);
    if (path != null && path.isNotEmpty) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }
}
