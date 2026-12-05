import 'package:material_ui/material_ui.dart';

/// Палитра Flash, синхронизированная с веб-клиентом.
abstract final class FlashColors {
  static const bg = Color(0xFF050505);
  static const surface = Color(0xFF0D0D12);
  static const surfaceHigh = Color(0xFF15151C);
  static const surfaceHigher = Color(0xFF1E1E27);
  static const accent = Color(0xFFFF2D6F);
  static const accentHover = Color(0xFFFF4585);
  static const accentSoft = Color(0x33FF2D6F);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFF8B8B96);
  static const textMuted = Color(0xFF4A4A55);
  static const green = Color(0xFF22C55E);
  static const red = Color(0xFFEF4444);
  static const yellow = Color(0xFFEAB308);
  static const border = Color(0x14FFFFFF);
  static const borderStrong = Color(0x24FFFFFF);
}

abstract final class FlashTheme {
  static Color accentOf(BuildContext context) =>
      Theme.of(context).colorScheme.primary;

  static Color accentHoverOf(BuildContext context) =>
      Theme.of(context).colorScheme.secondary;

  static Color accentSoftOf(BuildContext context) =>
      Theme.of(context).colorScheme.primary.withValues(alpha: 0.2);

  static ThemeData dark({Color accent = FlashColors.accent}) {
    final accentHover = Color.lerp(accent, Colors.white, 0.18)!;
    final accentSoft = accent.withValues(alpha: 0.2);
    final scheme = ColorScheme.dark(
      primary: accent,
      onPrimary: Colors.white,
      primaryContainer: accentSoft,
      onPrimaryContainer: FlashColors.textPrimary,
      secondary: accentHover,
      onSecondary: Colors.white,
      surface: FlashColors.surface,
      onSurface: FlashColors.textPrimary,
      surfaceContainerHighest: FlashColors.surfaceHigher,
      error: FlashColors.red,
      onError: Colors.white,
      outline: FlashColors.borderStrong,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: FlashColors.bg,
    );

    final textTheme = base.textTheme
        .apply(
          bodyColor: FlashColors.textPrimary,
          displayColor: FlashColors.textPrimary,
        )
        .copyWith(
          headlineMedium: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
          ),
          headlineSmall: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
          ),
          titleLarge: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
          titleMedium: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: const TextStyle(fontSize: 14, height: 1.35),
          bodySmall: const TextStyle(fontSize: 12, height: 1.3),
          labelLarge: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: FlashColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: FlashColors.textPrimary),
        titleTextStyle: TextStyle(
          color: FlashColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      iconTheme: const IconThemeData(color: FlashColors.textSecondary),
      dividerTheme: const DividerThemeData(
        color: FlashColors.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: FlashColors.surfaceHigh,
        isDense: true,
        hintStyle: const TextStyle(color: FlashColors.textMuted),
        labelStyle: const TextStyle(color: FlashColors.textSecondary),
        prefixIconColor: FlashColors.textSecondary,
        suffixIconColor: FlashColors.textSecondary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: _border(FlashColors.borderStrong),
        enabledBorder: _border(FlashColors.border),
        focusedBorder: _border(accent, width: 1.4),
        errorBorder: _border(FlashColors.red),
        focusedErrorBorder: _border(FlashColors.red, width: 1.4),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: FlashColors.textPrimary,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: FlashColors.borderStrong),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: FlashColors.surfaceHigher,
        contentTextStyle: const TextStyle(color: FlashColors.textPrimary),
        actionTextColor: accent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: FlashColors.surfaceHigh,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: FlashColors.surfaceHigh,
        modalBarrierColor: Color(0xCC000000),
        showDragHandle: true,
        dragHandleColor: FlashColors.textMuted,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
      listTileTheme: const ListTileThemeData(
        iconColor: FlashColors.textSecondary,
        textColor: FlashColors.textPrimary,
      ),
      splashColor: accentSoft,
      highlightColor: FlashColors.border,
    );
  }

  static OutlineInputBorder _border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}
