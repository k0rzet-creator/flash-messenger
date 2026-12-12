import 'package:shared_preferences/shared_preferences.dart';

const statusPresets = <String>[
  'В сети',
  'Ушёл кодить',
  'Ем шаурму',
  'Слушаю музыку',
  'На встрече',
  'Не беспокоить',
];

/// Custom status is a local-only setting: it is never uploaded to the server.
class CustomStatus {
  static const _key = 'flash_custom_status';

  static Future<String> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_key) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> save(String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final clean = value.trim();
      if (clean.isEmpty) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, clean.length > 40 ? clean.substring(0, 40) : clean);
      }
    } catch (_) {}
  }
}
