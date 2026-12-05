import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/storage.dart';
import '../models/server_profile.dart';
import '../models/user.dart';
import '../services/api_client.dart';

class AppState {
  const AppState({
    this.profiles = const [],
    this.activeProfileId,
    this.token,
    this.connectToken,
    this.user,
  });

  final List<ServerProfile> profiles;
  final String? activeProfileId;
  final String? token;
  final String? connectToken;
  final AppUser? user;

  ServerProfile? get activeProfile =>
      profiles.firstWhereOrNull((profile) => profile.id == activeProfileId);

  bool get hasSession => activeProfile != null && token != null;

  static const _unset = Object();

  AppState copyWith({
    List<ServerProfile>? profiles,
    Object? activeProfileId = _unset,
    Object? token = _unset,
    Object? connectToken = _unset,
    Object? user = _unset,
  }) {
    return AppState(
      profiles: profiles ?? this.profiles,
      activeProfileId: identical(activeProfileId, _unset)
          ? this.activeProfileId
          : activeProfileId as String?,
      token: identical(token, _unset) ? this.token : token as String?,
      connectToken: identical(connectToken, _unset)
          ? this.connectToken
          : connectToken as String?,
      user: identical(user, _unset) ? this.user : user as AppUser?,
    );
  }
}

final appControllerProvider = AsyncNotifierProvider<AppController, AppState>(
  AppController.new,
);

final apiClientProvider = Provider<ApiClient?>((ref) {
  final app = ref.watch(appControllerProvider).value;
  final profile = app?.activeProfile;
  final token = app?.token;
  if (profile == null || token == null) return null;
  return ApiClient(
    profile: profile,
    token: token,
    connectToken: app?.connectToken,
  );
});

class AppController extends AsyncNotifier<AppState> {
  LocalStore get _local => ref.read(localStoreProvider);
  SecureStore get _secure => ref.read(secureStoreProvider);

  AppState? get _current => state.value;

  @override
  Future<AppState> build() async {
    var profiles = await _local.loadProfiles();
    var activeId = await _local.loadActiveProfileId();

    // На первом запуске добавляем официальный сервер, чтобы не начинать
    // с пустого экрана. Профиль можно переименовать, изменить или удалить.
    if (profiles.isEmpty) {
      final official = ServerProfile.create(
        name: 'Flash',
        url: 'https://flash-msg.site',
      );
      profiles = [official];
      activeId = official.id;
      await _local.saveProfiles(profiles);
      await _local.saveActiveProfileId(activeId);
    }

    if (activeId != null &&
        !profiles.any((profile) => profile.id == activeId)) {
      activeId = null;
      await _local.saveActiveProfileId(null);
    }

    String? token;
    String? connectToken;
    AppUser? user;
    if (activeId != null) {
      token = await _secure.readToken(activeId);
      connectToken = await _secure.readConnectToken(activeId);
      user = await _local.loadUser(activeId);
    }

    return AppState(
      profiles: profiles,
      activeProfileId: activeId,
      token: token,
      connectToken: connectToken,
      user: user,
    );
  }

  Future<void> addProfile(ServerProfile profile) async {
    final data = _current;
    if (data == null) return;
    final profiles = [
      ...data.profiles.where((item) => item.id != profile.id),
      profile,
    ];
    await _local.saveProfiles(profiles);
    if (!ref.mounted) return;
    state = AsyncData(data.copyWith(profiles: profiles));
    await selectProfile(profile.id);
  }

  Future<void> updateProfile(ServerProfile updated) async {
    final data = _current;
    if (data == null) return;
    final previous = data.profiles.firstWhereOrNull(
      (profile) => profile.id == updated.id,
    );
    final profiles = data.profiles
        .map((profile) => profile.id == updated.id ? updated : profile)
        .toList(growable: false);
    await _local.saveProfiles(profiles);

    var token = data.token;
    var connectToken = data.connectToken;
    var user = data.user;
    final isActive = data.activeProfileId == updated.id;
    final addressChanged =
        previous != null &&
        (previous.baseUrl != updated.baseUrl ||
            previous.serverPassword != updated.serverPassword);
    if (isActive && addressChanged) {
      await _secure.deleteProfileSecrets(updated.id);
      await _local.deleteUser(updated.id);
      token = null;
      connectToken = null;
      user = null;
    }

    if (!ref.mounted) return;
    state = AsyncData(
      data.copyWith(
        profiles: profiles,
        token: token,
        connectToken: connectToken,
        user: user,
      ),
    );
  }

  Future<void> removeProfile(String profileId) async {
    final data = _current;
    if (data == null) return;
    final wasActive = data.activeProfileId == profileId;
    final profiles = data.profiles
        .where((profile) => profile.id != profileId)
        .toList(growable: false);

    await _local.saveProfiles(profiles);
    await _secure.deleteProfileSecrets(profileId);
    await _local.deleteUser(profileId);
    if (wasActive) await _local.saveActiveProfileId(null);

    if (!ref.mounted) return;
    state = AsyncData(
      data.copyWith(
        profiles: profiles,
        activeProfileId: wasActive ? null : data.activeProfileId,
        token: wasActive ? null : data.token,
        connectToken: wasActive ? null : data.connectToken,
        user: wasActive ? null : data.user,
      ),
    );
  }

  Future<void> selectProfile(String profileId) async {
    final data = _current;
    if (data == null) return;
    if (!data.profiles.any((profile) => profile.id == profileId)) return;

    final token = await _secure.readToken(profileId);
    final connectToken = await _secure.readConnectToken(profileId);
    final user = await _local.loadUser(profileId);
    await _local.saveActiveProfileId(profileId);

    if (!ref.mounted) return;
    state = AsyncData(
      data.copyWith(
        activeProfileId: profileId,
        token: token,
        connectToken: connectToken,
        user: user,
      ),
    );
  }

  Future<void> saveSession({
    required String token,
    required AppUser user,
    String? connectToken,
    String? username,
  }) async {
    final data = _current;
    final profile = data?.activeProfile;
    if (data == null || profile == null) return;

    await _secure.writeToken(profile.id, token);
    await _secure.writeConnectToken(profile.id, connectToken);
    await _local.saveUser(profile.id, user);

    var profiles = data.profiles;
    if (username != null && username.isNotEmpty) {
      profiles = data.profiles
          .map(
            (item) => item.id == profile.id
                ? item.copyWith(lastUsername: username)
                : item,
          )
          .toList(growable: false);
      await _local.saveProfiles(profiles);
    }

    if (!ref.mounted) return;
    state = AsyncData(
      data.copyWith(
        profiles: profiles,
        token: token,
        connectToken: connectToken,
        user: user,
      ),
    );
  }

  Future<void> updateUser(AppUser user) async {
    final data = _current;
    final profile = data?.activeProfile;
    if (data == null || profile == null) return;
    await _local.saveUser(profile.id, user);
    if (!ref.mounted) return;
    state = AsyncData(data.copyWith(user: user));
  }

  Future<void> logout({bool remote = true}) async {
    final data = _current;
    final profile = data?.activeProfile;
    if (data == null || profile == null) return;

    final token = data.token;
    if (remote && token != null) {
      // Локальный выход не должен ждать сеть.
      unawaited(
        ApiClient(
          profile: profile,
          token: token,
        ).logout().catchError((Object _) {}),
      );
    }

    await _secure.deleteProfileSecrets(profile.id);
    await _local.deleteUser(profile.id);

    if (!ref.mounted) return;
    state = AsyncData(
      data.copyWith(token: null, connectToken: null, user: null),
    );
  }

  Future<void> sessionExpired() async {
    final data = _current;
    final profile = data?.activeProfile;
    if (data == null || profile == null) return;
    await _secure.deleteProfileSecrets(profile.id);
    await _local.deleteUser(profile.id);
    if (!ref.mounted) return;
    state = AsyncData(
      data.copyWith(token: null, connectToken: null, user: null),
    );
  }
}
