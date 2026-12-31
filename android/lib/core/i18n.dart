/// Lightweight two-language helper (Russian / English).
///
/// The active language lives in [AppearanceState] and is mirrored here so plain
/// helper functions (formatting, update dialogs, etc.) can translate too.
class AppLang {
  AppLang._();

  static String _code = 'ru';

  static String get code => _code;
  static bool get isEn => _code == 'en';

  static void set(String value) {
    _code = value == 'en' ? 'en' : 'ru';
  }

  /// Pick Russian or English text for the active UI language.
  static String t(String ru, String en) => _code == 'en' ? en : ru;
}

String tr(String ru, String en) => AppLang.t(ru, en);
