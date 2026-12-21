import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../core/errors.dart';
import '../models/chat.dart';
import '../models/chat_info.dart';
import '../models/message.dart';
import '../models/privacy_policy.dart';
import '../models/server_profile.dart';
import '../models/sticker.dart';
import '../models/user.dart';

class ServerInfo {
  const ServerInfo({
    required this.name,
    required this.passwordRequired,
    required this.registrationOpen,
    required this.captchaEnabled,
    this.captchaSiteKey,
  });

  final String name;
  final bool passwordRequired;
  final bool registrationOpen;
  final bool captchaEnabled;
  final String? captchaSiteKey;

  factory ServerInfo.fromJson(Map<String, dynamic> json) {
    return ServerInfo(
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? json['name'] as String
          : 'Flash',
      passwordRequired: json['password_required'] == true,
      registrationOpen: json['registration_open'] != false,
      captchaEnabled: json['captcha_enabled'] == true,
      captchaSiteKey: json['captcha_site_key'] as String?,
    );
  }
}

class AuthSession {
  const AuthSession({required this.token, required this.user});

  final String token;
  final AppUser user;
}

class ApiClient {
  ApiClient({required this.profile, this.token, this.connectToken});

  final ServerProfile profile;
  final String? token;
  final String? connectToken;

  late final Dio _dio = _createDio();

  Dio _createDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl: profile.baseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 20),
        headers: const {'Accept': 'application/json'},
      ),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (token != null && token!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          if (connectToken != null && connectToken!.isNotEmpty) {
            options.headers['X-Connect-Token'] = connectToken;
          }
          handler.next(options);
        },
      ),
    );
    return dio;
  }

  Future<ServerInfo> serverInfo() => _guard(() async {
    final response = await _dio.get('/api/server-info');
    final data = response.data;
    if (data is Map &&
        (data.containsKey('password_required') ||
            data.containsKey('registration_open'))) {
      return ServerInfo.fromJson(data.cast<String, dynamic>());
    }
    throw const ApiException('Сервер вернул неожиданный ответ');
  });

  Future<PrivacyPolicy> privacy() => _guard(() async {
    final response = await _dio.get('/api/privacy');
    final data = response.data;
    if (data is Map) {
      return PrivacyPolicy.fromJson(data.cast<String, dynamic>());
    }
    throw const ApiException('Сервер не вернул политику конфиденциальности');
  });

  Future<String> connect() => _guard(() async {
    final response = await _dio.post(
      '/api/connect',
      data: {'password': profile.serverPassword},
    );
    final data = response.data;
    if (data is Map && data['connect_token'] is String) {
      return data['connect_token'] as String;
    }
    throw const ApiException('Сервер не выдал токен подключения');
  });

  Future<AuthSession> login({
    required String username,
    required String password,
  }) => _guard(() async {
    final response = await _dio.post(
      '/api/login',
      data: {'username': username, 'password': password, 'recaptcha_token': '', 'platform': 'android'},
    );
    final data = response.data;
    if (data is Map && data['token'] is String && data['user'] is Map) {
      return AuthSession(
        token: data['token'] as String,
        user: AppUser.fromJson((data['user'] as Map).cast<String, dynamic>()),
      );
    }
    throw const ApiException('Сервер вернул неожиданный ответ при входе');
  });

  Future<AuthSession> register({
    required String username,
    required String password,
    required String displayName,
  }) => _guard(() async {
    final response = await _dio.post(
      '/api/register',
      data: {
        'username': username,
        'password': password,
        'display_name': displayName,
        'recaptcha_token': '',
        'platform': 'android',
      },
    );
    final data = response.data;
    if (data is Map && data['token'] is String && data['user'] is Map) {
      return AuthSession(
        token: data['token'] as String,
        user: AppUser.fromJson((data['user'] as Map).cast<String, dynamic>()),
      );
    }
    throw const ApiException('Сервер вернул неожиданный ответ при регистрации');
  });

  Future<AppUser> me() => _guard(() async {
    final response = await _dio.get('/api/me');
    final data = response.data;
    if (data is Map) {
      return AppUser.fromJson(data.cast<String, dynamic>());
    }
    throw const ApiException('Сервер вернул неожиданный ответ');
  });

  /// ICE-серверы для WebRTC (STUN/TURN), настроенные на сервере Flash.
  Future<List<Map<String, dynamic>>> fetchIceServers() => _guard(() async {
    final response = await _dio.get('/api/ice');
    final data = response.data;
    final raw = data is Map ? data['ice_servers'] : null;
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((item) => item.cast<String, dynamic>())
          .toList(growable: false);
    }
    return const [];
  });

  Future<AppUser> fetchUser(String username) => _guard(() async {
    final response = await _dio.get(
      '/api/users/${Uri.encodeComponent(username)}',
    );
    final data = response.data;
    if (data is Map) {
      return AppUser.fromJson(data.cast<String, dynamic>());
    }
    throw const ApiException('Сервер не вернул профиль');
  });

  Future<String> createDirectChat(String userId) => _guard(() async {
    final response = await _dio.post(
      '/api/chats/direct',
      data: {'other_user_id': userId},
    );
    final data = response.data;
    if (data is Map && data['chat_id'] is String) {
      return data['chat_id'] as String;
    }
    throw const ApiException('Сервер не вернул чат');
  });

  Future<AppUser> updateProfile({
    required String username,
    required String displayName,
    required String bio,
    String nameStyle = '',
  }) => _guard(() async {
    final response = await _dio.post(
      '/api/profile',
      data: {
        'username': username,
        'display_name': displayName,
        'bio': bio,
        'name_style': nameStyle,
      },
    );
    final data = response.data;
    if (data is Map && data['user'] is Map) {
      return AppUser.fromJson((data['user'] as Map).cast<String, dynamic>());
    }
    throw const ApiException('Сервер не вернул профиль');
  });

  Future<String> uploadAvatar(String path) => _guard(() async {
    final form = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(path),
    });
    final response = await _dio.post('/api/profile/avatar', data: form);
    final data = response.data;
    if (data is Map && data['avatar_url'] is String) {
      return data['avatar_url'] as String;
    }
    throw const ApiException('Сервер не вернул аватар');
  });

  Future<void> logout() => _guard(() async {
    await _dio.post('/api/logout');
  });

  Future<void> deleteAccount() => _guard(() async {
    await _dio.delete('/api/account');
  });

  Future<List<Chat>> fetchChats() => _guard(() async {
    final response = await _dio.get('/api/chats');
    final data = response.data;
    if (data is! List) {
      throw const ApiException('Сервер вернул неожиданный список чатов');
    }
    return data
        .whereType<Map>()
        .map((item) => Chat.fromJson(item.cast<String, dynamic>()))
        .where((chat) => chat.id.isNotEmpty)
        .toList(growable: false);
  });

  Future<List<Message>> fetchMessages(
    String chatId, {
    int limit = 100,
    int before = 0,
  }) => _guard(() async {
    final response = await _dio.get(
      '/api/messages/$chatId',
      queryParameters: {'limit': limit, if (before > 0) 'before': before},
    );
    final data = response.data;
    if (data is! Map || data['messages'] is! List) {
      throw const ApiException('Сервер вернул неожиданную историю сообщений');
    }
    return (data['messages'] as List)
        .whereType<Map>()
        .map((item) => Message.fromJson(item.cast<String, dynamic>()))
        .where((message) => message.id.isNotEmpty)
        .toList(growable: false);
  });

  Future<List<int>> fetchChatKey(String chatId) => _guard(() async {
    final response = await _dio.get('/api/chats/$chatId/key');
    final data = response.data;
    if (data is Map && data['chat_key'] is String) {
      return base64Decode(data['chat_key'] as String);
    }
    throw const ApiException('Сервер не выдал ключ чата');
  });

  Future<Message> sendMessage({
    required String chatId,
    required String contentEncrypted,
    required String iv,
    String? fileId,
    bool isSticker = false,
    String? replyTo,
    String kind = 'text',
    int duration = 0,
  }) => _guard(() async {
    final data = <String, dynamic>{
      'chat_id': chatId,
      'content_encrypted': contentEncrypted,
      'iv': iv,
      'is_sticker': isSticker ? 1 : 0,
      'kind': kind,
      'duration': duration,
    };
    if (fileId != null) data['file_id'] = fileId;
    if (replyTo != null) data['reply_to'] = replyTo;
    final response = await _dio.post('/api/messages', data: data);
    final responseData = response.data;
    if (responseData is Map) {
      return Message.fromJson(responseData.cast<String, dynamic>());
    }
    throw const ApiException('Сервер вернул неожиданный ответ');
  });

  Future<String> uploadFile({
    required String chatId,
    required String path,
    required String fileName,
  }) => _guard(() async {
    final digest = await sha256.bind(File(path).openRead()).first;
    final form = FormData.fromMap({
      'chat_id': chatId,
      'hash': digest.toString(),
      'file': await MultipartFile.fromFile(path, filename: fileName),
    });
    final response = await _dio.post('/api/upload', data: form);
    final data = response.data;
    if (data is Map && data['file_id'] is String) {
      return data['file_id'] as String;
    }
    throw const ApiException('Сервер не вернул файл');
  });

  Future<Uint8List> downloadFile(String fileId) => _guard(() async {
    final response = await _dio.get<List<int>>(
      '/api/files/$fileId',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  });

  Future<Message?> fetchMessage(String chatId, String msgId) =>
      _guard(() async {
        final response = await _dio.get(
          '/api/messages/$chatId/search',
          queryParameters: {'q': msgId},
        );
        final data = response.data;
        if (data is List && data.isNotEmpty && data.first is Map) {
          return Message.fromJson((data.first as Map).cast<String, dynamic>());
        }
        return null;
      });

  Future<List<MessageReaction>> reactToMessage({
    required String msgId,
    required String emoji,
  }) => _guard(() async {
    final response = await _dio.post(
      '/api/messages/react',
      data: {'msg_id': msgId, 'emoji': emoji},
    );
    final data = response.data;
    if (data is Map && data['reactions'] is List) {
      return (data['reactions'] as List)
          .whereType<Map>()
          .map((item) => MessageReaction.fromJson(item.cast<String, dynamic>()))
          .toList(growable: false);
    }
    return const [];
  });

  Future<List<StickerPack>> fetchStickerPacks() => _guard(() async {
    final response = await _dio.get('/api/stickers/packs');
    final data = response.data;
    if (data is! List) {
      throw const ApiException('Сервер не вернул стикеры');
    }
    return data
        .whereType<Map>()
        .map((item) => StickerPack.fromJson(item.cast<String, dynamic>()))
        .where((pack) => pack.id.isNotEmpty)
        .toList(growable: false);
  });

  Future<StickerPack> fetchStickerPackByFile(String fileId) => _guard(() async {
    final response = await _dio.get(
      '/api/stickers/by-file/${Uri.encodeComponent(fileId)}',
    );
    final data = response.data;
    if (data is Map) {
      return StickerPack.fromJson(data.cast<String, dynamic>());
    }
    throw const ApiException('Стикер-пак не найден');
  });

  Future<void> subscribeStickerPack(String packId) => _guard(() async {
    await _dio.post('/api/stickers/packs/subscribe', data: {'pack_id': packId});
  });

  Future<String> createStickerPack(String name) => _guard(() async {
    final response = await _dio.post(
      '/api/stickers/packs/create',
      data: {'name': name.trim()},
    );
    final data = response.data;
    if (data is Map && data['id'] is String) return data['id'] as String;
    throw const ApiException('Сервер не создал стикер-пак');
  });

  Future<void> deleteStickerPack(String packId) => _guard(() async {
    await _dio.post(
      '/api/stickers/packs/delete',
      data: {'pack_id': packId},
    );
  });

  Future<String> addStickerToPack({
    required String packId,
    required String path,
    required String fileName,
  }) => _guard(() async {
    final digest = await sha256.bind(File(path).openRead()).first;
    final form = FormData.fromMap({
      'pack_id': packId,
      'hash': digest.toString(),
      'sticker': await MultipartFile.fromFile(path, filename: fileName),
    });
    final response = await _dio.post('/api/stickers/add', data: form);
    final data = response.data;
    if (data is Map && data['file_id'] is String) {
      return data['file_id'] as String;
    }
    throw const ApiException('Сервер не добавил стикер');
  });

  Future<void> editMessage({
    required String msgId,
    required String contentEncrypted,
    required String iv,
  }) => _guard(() async {
    await _dio.post(
      '/api/messages/edit',
      data: {
        'msg_id': msgId,
        'content_encrypted': contentEncrypted,
        'iv': iv,
      },
    );
  });

  Future<void> deleteMessage(String msgId) => _guard(() async {
    await _dio.post('/api/messages/delete', data: {'msg_id': msgId});
  });

  String fileUrl(String fileId) => '${profile.baseUrl}/api/files/$fileId';

  Map<String, String> get fileHeaders => {
    if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
    if (connectToken != null && connectToken!.isNotEmpty)
      'X-Connect-Token': connectToken!,
  };

  Future<void> markRead(String chatId) => _guard(() async {
    await _dio.post('/api/chats/read', data: {'chat_id': chatId});
  });

  Future<void> setPinned(String chatId, bool pinned) => _guard(() async {
    await _dio.post('/api/chats/pin', data: {'chat_id': chatId, 'pin': pinned});
  });

  Future<void> setBlocked(String chatId, bool blocked) => _guard(() async {
    await _dio.post(
      '/api/chats/block',
      data: {'chat_id': chatId, 'block': blocked},
    );
  });

  // ------------------------------------------------------- поиск и группы

  Future<List<Map<String, dynamic>>> search(
    String query, {
    String type = 'chats',
  }) => _guard(() async {
    final response = await _dio.get(
      '/api/search',
      queryParameters: {'q': query, 'type': type},
    );
    final data = response.data;
    if (data is! List) return const [];
    return data.whereType<Map>().map((item) => item.cast<String, dynamic>()).toList(growable: false);
  });

  Future<ChatInfo> fetchChatInfo(String chatId) => _guard(() async {
    final response = await _dio.get('/api/chats/$chatId/info');
    final data = response.data;
    if (data is Map) return ChatInfo.fromJson(data.cast<String, dynamic>());
    throw const ApiException('Сервер не вернул данные чата');
  });

  Future<String> createChat({
    required String name,
    required String type,
    String bio = '',
    String username = '',
  }) => _guard(() async {
    final response = await _dio.post(
      '/api/chats/create',
      data: {
        'name': name,
        'type': type,
        'bio': bio,
        'username': username,
      },
    );
    final data = response.data;
    if (data is Map && data['chat_id'] is String) return data['chat_id'] as String;
    throw const ApiException('Сервер не создал чат');
  });

  Future<String> joinChat({String inviteCode = '', String username = ''}) =>
      _guard(() async {
        final response = await _dio.post(
          '/api/chats/join',
          data: {
            if (inviteCode.isNotEmpty) 'invite_code': inviteCode,
            if (username.isNotEmpty) 'username': username,
          },
        );
        final data = response.data;
        if (data is Map && data['chat_id'] is String) return data['chat_id'] as String;
        throw const ApiException('Не удалось вступить в чат');
      });

  Future<void> updateChatInfo(
    String chatId, {
    String? name,
    String? bio,
    String? username,
    bool? isPublic,
  }) => _guard(() async {
    await _dio.post(
      '/api/chats/$chatId/update',
      data: {
        if (name != null) 'name': name,
        if (bio != null) 'bio': bio,
        if (username != null) 'username': username,
        if (isPublic != null) 'is_public': isPublic,
      },
    );
  });

  Future<String> uploadChatAvatar(String chatId, String path) => _guard(() async {
    final form = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(path),
    });
    final response = await _dio.post('/api/chats/$chatId/avatar', data: form);
    final data = response.data;
    if (data is Map && data['avatar_url'] is String) {
      return data['avatar_url'] as String;
    }
    throw const ApiException('Сервер не вернул аватар чата');
  });

  Future<String> regenerateInvite(String chatId) => _guard(() async {
    final response = await _dio.post('/api/chats/$chatId/invite/regenerate');
    final data = response.data;
    if (data is Map && data['invite_code'] is String) {
      return data['invite_code'] as String;
    }
    throw const ApiException('Сервер не выдал приглашение');
  });

  Future<void> manageMember(
    String chatId,
    String userId,
    String action, {
    bool? mute,
    bool? promote,
  }) => _guard(() async {
    await _dio.post(
      '/api/chats/$chatId/member/manage',
      data: {
        'user_id': userId,
        'action': action,
        if (mute != null) 'mute': mute,
        if (promote != null) 'promote': promote,
      },
    );
  });

  Future<void> leaveChat(String chatId) => _guard(() async {
    await _dio.post('/api/chats/$chatId/leave');
  });

  Future<void> deleteChat(String chatId) => _guard(() async {
    await _dio.post('/api/chats/$chatId/delete');
  });

  // ------------------------------------------------------------- сессии

  Future<List<SessionInfo>> fetchSessions() => _guard(() async {
    final response = await _dio.get('/api/sessions');
    final data = response.data;
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => SessionInfo.fromJson(item.cast<String, dynamic>()))
        .toList(growable: false);
  });

  Future<void> revokeSession(String sessionId) => _guard(() async {
    await _dio.post('/api/sessions/revoke', data: {'session_id': sessionId});
  });

  Future<int> revokeOtherSessions() => _guard(() async {
    final response = await _dio.post('/api/sessions/revoke-others');
    final data = response.data;
    if (data is Map) return (data['revoked'] as num?)?.toInt() ?? 0;
    return 0;
  });

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      throw mapApiError(error);
    }
  }
}
