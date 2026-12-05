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
];

class AppearanceState {
  const AppearanceState({
    this.accentHex = '#FF2D6F',
    this.wallpaper = 'default',
  });

  final String accentHex;
  final String wallpaper;

  Color get accent {
    final hex = accentHex.replaceFirst('#', '');
    return Color(int.parse('FF$hex', radix: 16));
  }

  WallpaperPreset get wallpaperPreset => wallpaperPresets.firstWhere(
    (preset) => preset.id == wallpaper,
    orElse: () => wallpaperPresets.first,
  );

  AppearanceState copyWith({String? accentHex, String? wallpaper}) {
    return AppearanceState(
      accentHex: accentHex ?? this.accentHex,
      wallpaper: wallpaper ?? this.wallpaper,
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

  @override
  Future<AppearanceState> build() async {
    final prefs = await SharedPreferences.getInstance();
    return AppearanceState(
      accentHex: prefs.getString(_accentKey) ?? '#FF2D6F',
      wallpaper: prefs.getString(_wallpaperKey) ?? 'default',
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

  Future<void> reset() async {
    state = const AsyncData(AppearanceState());
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accentKey);
    await prefs.remove(_wallpaperKey);
  }
}
