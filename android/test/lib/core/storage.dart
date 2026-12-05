import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/server_profile.dart';
import '../models/user.dart';

final localStoreProvider = Provider<LocalStore>((ref) => LocalStore());
final secureStoreProvider = Provider<SecureStore>((ref) => SecureStore());

/// Несекретные данные: список серверов, активный профиль, последний пользователь.
class LocalStore {
  static const _profilesKey = 'flash.profiles.v1';
  static const _activeProfileKey = 'flash.active_profile.v1';
  static String _userKey(String profileId) => 'flash.user.v1.$profileId';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _preferences async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<List<ServerProfile>> loadProfiles() async {
    final prefs = await _preferences;
    final raw = prefs.getString(_profilesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => ServerProfile.fromJson(item.cast<String, dynamic>()))
          .where(
            (profile) => profile.baseUrl.isNotEmpty && profile.id.isNotEmpty,
          )
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveProfiles(List<ServerProfile> profiles) async {
    final prefs = await _preferences;
    final raw = jsonEncode(
      profiles.map((profile) => profile.toJson()).toList(),
    );
    await prefs.setString(_profilesKey, raw);
  }

  Future<String?> loadActiveProfileId() async {
    final prefs = await _preferences;
    final value = prefs.getString(_activeProfileKey);
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> saveActiveProfileId(String? profileId) async {
    final prefs = await _preferences;
    if (profileId == null || profileId.isEmpty) {
      await prefs.remove(_activeProfileKey);
    } else {
      await prefs.setString(_activeProfileKey, profileId);
    }
  }

  Future<AppUser?> loadUser(String profileId) async {
    final prefs = await _preferences;
    final raw = prefs.getString(_userKey(profileId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return AppUser.fromJson(decoded.cast<String, dynamic>());
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveUser(String profileId, AppUser user) async {
    final prefs = await _preferences;
    await prefs.setString(_userKey(profileId), jsonEncode(user.toJson()));
  }

  Future<void> deleteUser(String profileId) async {
    final prefs = await _preferences;
    await prefs.remove(_userKey(profileId));
  }
}

/// Секреты: JWT и connect-token для каждого профиля.
class SecureStore {
  static const _storage = FlutterSecureStorage();

  static String _jwtKey(String profileId) => 'flash.jwt.$profileId';
  static String _connectKey(String profileId) =>
      'flash.connect_token.$profileId';

  Future<String?> readToken(String profileId) =>
      _storage.read(key: _jwtKey(profileId));

  Future<void> writeToken(String profileId, String? token) async {
    if (token == null || token.isEmpty) {
      await _storage.delete(key: _jwtKey(profileId));
    } else {
      await _storage.write(key: _jwtKey(profileId), value: token);
    }
  }

  Future<String?> readConnectToken(String profileId) =>
      _storage.read(key: _connectKey(profileId));

  Future<void> writeConnectToken(String profileId, String? token) async {
    if (token == null || token.isEmpty) {
      await _storage.delete(key: _connectKey(profileId));
    } else {
      await _storage.write(key: _connectKey(profileId), value: token);
    }
  }

  Future<void> deleteProfileSecrets(String profileId) async {
    await _storage.delete(key: _jwtKey(profileId));
    await _storage.delete(key: _connectKey(profileId));
  }
}
