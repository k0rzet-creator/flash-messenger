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

  /// Corner radius configured by the user (0..28).
  static double radiusOf(BuildContext context) =>
      (Theme.of(context).extension<_FlashRadius>()?.value ?? 16)
          .clamp(0, 28)
          .toDouble();

  static bool isMaterialYou(BuildContext context) =>
      Theme.of(context).extension<_FlashStyle>()?.value == 'material_you';

  /// Default app background (also used as the plain wallpaper). Scaffolds are
  /// transparent so the app-wide background layer shows through everywhere.
  static Color backgroundOf(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return isMaterialYou(context) ? scheme.surface : FlashColors.bg;
  }

  /// Fill for the user's own message bubbles. Material You uses the softer
  /// tonal container instead of the pastel primary to avoid harsh contrast.
  static Color mineFill(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return isMaterialYou(context)
        ? scheme.primaryContainer
        : scheme.primary;
  }

  static Color onMineFill(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return isMaterialYou(context)
        ? scheme.onPrimaryContainer
        : scheme.onPrimary;
  }

  /// Fill for selected pills / badges.
  static Color selectedFill(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return isMaterialYou(context)
        ? scheme.secondaryContainer
        : scheme.primary;
  }

  static Color onSelectedFill(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return isMaterialYou(context)
        ? scheme.onSecondaryContainer
        : scheme.onPrimary;
  }

  /// Classic dark Flash look with custom accent and corner radius.
  static ThemeData dark({
    Color accent = FlashColors.accent,
    double radius = 16,
    String style = 'dark',
  }) {
    final normalizedRadius = radius.clamp(0, 28).toDouble();
    if (style == 'material_you') {
      return _materialYou(accent: accent, radius: normalizedRadius);
    }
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
      surfaceContainerLowest: FlashColors.bg,
      surfaceContainerLow: FlashColors.surface,
      surfaceContainer: FlashColors.surface,
      surfaceContainerHigh: FlashColors.surfaceHigh,
      surfaceContainerHighest: FlashColors.surfaceHigher,
      error: FlashColors.red,
      onError: Colors.white,
      outline: FlashColors.borderStrong,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      extensions: [_FlashRadius(normalizedRadius), const _FlashStyle('dark')],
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
      appBarTheme: AppBarTheme(
        backgroundColor: FlashColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: FlashColors.textPrimary),
        titleTextStyle: const TextStyle(
          color: FlashColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(normalizedRadius),
          ),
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
        border: _border(FlashColors.borderStrong, normalizedRadius),
        enabledBorder: _border(FlashColors.border, normalizedRadius),
        focusedBorder: _border(accent, normalizedRadius, width: 1.4),
        errorBorder: _border(FlashColors.red, normalizedRadius),
        focusedErrorBorder: _border(
          FlashColors.red,
          normalizedRadius,
          width: 1.4,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(normalizedRadius),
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
            borderRadius: BorderRadius.circular(normalizedRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              normalizedRadius < 12 ? normalizedRadius : 14,
            ),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: FlashColors.surfaceHigher,
        contentTextStyle: const TextStyle(color: FlashColors.textPrimary),
        actionTextColor: accent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            normalizedRadius.clamp(8, 24).toDouble(),
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: FlashColors.surfaceHigh,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: FlashColors.surfaceHigh,
        modalBarrierColor: const Color(0xCC000000),
        showDragHandle: true,
        dragHandleColor: FlashColors.textMuted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(normalizedRadius + 8),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: FlashColors.surfaceHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(normalizedRadius + 8),
        ),
      ),
      cardTheme: CardThemeData(
        color: FlashColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(normalizedRadius + 2),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            normalizedRadius.clamp(8, 999).toDouble(),
          ),
        ),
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

  /// Material You / Material 3: dynamic tonal palette generated from the
  /// accent seed, large rounded shapes and pill buttons.
  static ThemeData _materialYou({required Color accent, required double radius}) {
    // Slightly lowered contrast keeps Material You calm and easy on the eyes
    // instead of the harsh pastel-on-black look of the default tonal scheme.
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
      contrastLevel: -0.35,
    );
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      extensions: [_FlashRadius(radius), const _FlashStyle('material_you')],
    );

    final textTheme = base.textTheme
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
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
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
      iconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.4),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        isDense: true,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 16,
        ),
        border: _border(scheme.outlineVariant, radius + 4),
        enabledBorder: _border(scheme.outlineVariant, radius + 4),
        focusedBorder: _border(scheme.primary, radius + 4, width: 2),
        errorBorder: _border(scheme.error, radius + 4),
        focusedErrorBorder: _border(scheme.error, radius + 4, width: 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          shape: const StadiumBorder(),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.clamp(12, 28).toDouble()),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        selectedColor: scheme.secondaryContainer,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        labelStyle: TextStyle(color: scheme.onSurface, fontSize: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            radius.clamp(8, 999).toDouble(),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        actionTextColor: scheme.inversePrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: scheme.surfaceContainerHigh,
        modalBarrierColor: Colors.black.withValues(alpha: 0.6),
        showDragHandle: true,
        dragHandleColor: scheme.onSurfaceVariant,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radius.clamp(20, 32).toDouble()),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.clamp(20, 32).toDouble()),
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius + 2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.secondaryContainer,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(color: scheme.onSurface, fontSize: 12),
        ),
      ),
      splashColor: scheme.primary.withValues(alpha: 0.14),
      highlightColor: scheme.primary.withValues(alpha: 0.08),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.clamp(12, 28).toDouble()),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: scheme.primary,
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: scheme.primary, width: 3),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }

  static OutlineInputBorder _border(Color color, double radius, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}

class _FlashRadius extends ThemeExtension<_FlashRadius> {
  const _FlashRadius(this.value);

  final double value;

  @override
  _FlashRadius copyWith({double? value}) => _FlashRadius(value ?? this.value);

  @override
  _FlashRadius lerp(ThemeExtension<_FlashRadius>? other, double t) {
    if (other is! _FlashRadius) return this;
    return _FlashRadius(value + (other.value - value) * t);
  }
}

class _FlashStyle extends ThemeExtension<_FlashStyle> {
  const _FlashStyle(this.value);

  final String value;

  @override
  _FlashStyle copyWith({String? value}) => _FlashStyle(value ?? this.value);

  @override
  _FlashStyle lerp(ThemeExtension<_FlashStyle>? other, double t) {
    return t < 0.5 || other is! _FlashStyle ? this : other;
  }
}
