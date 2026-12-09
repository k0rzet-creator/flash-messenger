import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AccentPreset {
  const AccentPreset(this.name, this.hex);

  final String name;
  final String hex;
}

const accentPresets = <AccentPreset>[
  AccentPreset('Flash', '#FF2D6F'),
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

class WallpaperPreset {
  const WallpaperPreset(this.id, this.name, this.colors);

  final String id;
  final String name;
  final List<Color> colors;
}

const wallpaperPresets = <WallpaperPreset>[
  WallpaperPreset('default', 'Стандартные', [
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
  WallpaperPreset('violet', 'Неон', [
    Color(0xFF160B24),
    Color(0xFF29113D),
    Color(0xFF050505),
  ]),
  WallpaperPreset('plum', 'Сливовый', [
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
  });

  final String accentHex;
  final String wallpaper;
  final String? customWallpaperPath;
  final double textScale;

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

  AppearanceState copyWith({
    String? accentHex,
    String? wallpaper,
    Object? customWallpaperPath = _unset,
    double? textScale,
  }) {
    return AppearanceState(
      accentHex: accentHex ?? this.accentHex,
      wallpaper: wallpaper ?? this.wallpaper,
      customWallpaperPath: identical(customWallpaperPath, _unset)
          ? this.customWallpaperPath
          : customWallpaperPath as String?,
      textScale: textScale ?? this.textScale,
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

  @override
  Future<AppearanceState> build() async {
    final prefs = await SharedPreferences.getInstance();
    final scale = prefs.getDouble(_textScaleKey) ?? 1;
    final path = prefs.getString(_wallpaperImageKey);
    return AppearanceState(
      accentHex: prefs.getString(_accentKey) ?? '#FF2D6F',
      wallpaper: prefs.getString(_wallpaperKey) ?? 'default',
      customWallpaperPath: path == null || path.isEmpty ? null : path,
      textScale: scale.clamp(0.85, 1.35),
    );
  }

  Future<void> setAccent(String hex) async {
    final current = state.value ?? const AppearanceState();
    state = AsyncData(current.copyWith(accentHex: hex));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accentKey, hex);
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
    state = const AsyncData(AppearanceState());
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accentKey);
    await prefs.remove(_wallpaperKey);
    await prefs.remove(_wallpaperImageKey);
    await prefs.remove(_textScaleKey);
    if (path != null && path.isNotEmpty) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }
}
