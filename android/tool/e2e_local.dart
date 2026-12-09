// Локальная проверка сетевого слоя приложения без Android:
// регистрация, вход, список чатов, WebSocket, presence, AES-GCM и read.
//
// Запуск (нужен локальный сервер Flash на 127.0.0.1:2212):
//   dart run tool/e2e_local.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:messenger/core/errors.dart';
import 'package:messenger/models/server_profile.dart';
import 'package:messenger/services/api_client.dart';
import 'package:messenger/services/socket_service.dart';

const _baseUrl = 'http://127.0.0.1:2212';

Future<void> main() async {
  final suffix = DateTime.now().millisecondsSinceEpoch % 1000000;
  final profile = ServerProfile.create(name: 'Local', url: _baseUrl);

  final anon = ApiClient(profile: profile);
  final info = await anon.serverInfo();
  _check(info.name.isNotEmpty, 'server-info отдаёт имя');
  _check(!info.captchaEnabled, 'капча выключена');
  final connectToken = await anon.connect();
  _check(connectToken.isNotEmpty, 'connect выдаёт токен');

  final dio = Dio(
    BaseOptions(
      baseUrl: _baseUrl,
      headers: {'X-Connect-Token': connectToken},
      validateStatus: (status) => status != null && status < 500,
    ),
  );

  final aliceName = 'e2e_alice_$suffix';
  final bobName = 'e2e_bob_$suffix';
  const password = 'secret123';
  final alice = await _register(dio, aliceName, password, 'Alice E2E');
  final bob = await _register(dio, bobName, password, 'Bob E2E');
  final aliceUser = (alice['user'] as Map).cast<String, dynamic>();
  final bobUser = (bob['user'] as Map).cast<String, dynamic>();
  _check(aliceUser['username'] == aliceName, 'регистрация Alice');
  _check(bobUser['username'] == bobName, 'регистрация Bob');

  // Неверный пароль: 401, но это не «истёкшая сессия».
  final wrong = ApiClient(profile: profile, connectToken: connectToken);
  try {
    await wrong.login(username: aliceName, password: 'wrong-password');
    throw StateError('вход с неверным паролем не должен проходить');
  } on ApiException catch (error) {
    _check(error.code == 'invalid_credentials', 'код invalid_credentials');
    _check(!error.isUnauthorized, 'неверный пароль не считается истёкшей сессией');
  }

  final aliceSession = await ApiClient(
    profile: profile,
    connectToken: connectToken,
  ).login(username: aliceName, password: password);
  final bobSession = await ApiClient(
    profile: profile,
    connectToken: connectToken,
  ).login(username: bobName, password: password);
  _check(aliceSession.token.isNotEmpty, 'вход Alice через ApiClient');
  _check(bobSession.user.username == bobName, 'вход Bob через ApiClient');

  final aliceApi = ApiClient(profile: profile, token: aliceSession.token);
  final bobApi = ApiClient(profile: profile, token: bobSession.token);

  final chatId = await _createDirect(dio, aliceSession.token, bobUser['id'] as String);
  _check(chatId.isNotEmpty, 'создан личный чат');

  final aliceChats = await aliceApi.fetchChats();
  _check(aliceChats.length == 1, 'у Alice один чат');
  _check(aliceChats.first.title == 'Bob E2E', 'название чата = имя Bob');
  _check(!aliceChats.first.isDirect || aliceChats.first.unread == 0, 'нет непрочитанных');

  // --- WebSocket ---
  final bobEvents = <SocketEvent>[];
  final aliceEvents = <SocketEvent>[];
  final bobConnected = Completer<void>();
  final bobOnline = Completer<void>();
  final aliceSocket = SocketService(
    uri: profile.websocketUri(aliceSession.token),
    onEvent: aliceEvents.add,
    onStatus: (_) {},
    onAuthError: () => _fail('Alice: WS auth error'),
  );
  final bobSocket = SocketService(
    uri: profile.websocketUri(bobSession.token),
    onEvent: (event) {
      bobEvents.add(event);
      if (event.type == 'presence' &&
          event.data['user_id'] == aliceSession.user.id &&
          event.data['status'] == 'online' &&
          !bobOnline.isCompleted) {
        bobOnline.complete();
      }
    },
    onStatus: (status) {
      if (status == SocketStatus.connected && !bobConnected.isCompleted) {
        bobConnected.complete();
      }
    },
    onAuthError: () => _fail('Bob: WS auth error'),
  );

  // Bob подключается первым, иначе он пропустит broadcast о входе Alice.
  bobSocket.connect();
  await _withTimeout(bobConnected.future, 'подключение WS Bob');
  aliceSocket.connect();
  await _withTimeout(bobOnline.future, 'presence Alice online у Bob');
  _check(true, 'presence: Bob видит Alice онлайн');

  // --- AES-GCM сообщение ---
  final key = await _chatKey(dio, chatId, aliceSession.token);
  final aes = AesGcm.with256bits();
  final nonce = aes.newNonce();
  final box = await aes.encrypt(
    utf8.encode('привет из e2e'),
    secretKey: SecretKey(key),
    nonce: nonce,
  );
  final ciphertext = base64Encode([...box.cipherText, ...box.mac.bytes]);
  final iv = base64Encode(nonce);

  final sendResponse = await dio.post(
    '/api/messages',
    data: {'chat_id': chatId, 'content_encrypted': ciphertext, 'iv': iv},
    options: Options(headers: _auth(aliceSession.token)),
  );
  _check(sendResponse.statusCode == 200, 'сообщение отправлено');

  final messageEvent = await _waitForEvent(bobEvents, 'message');
  final rawMessage = (messageEvent.data['message'] as Map).cast<String, dynamic>();
  _check(rawMessage['chat_id'] == chatId, 'событие message для нужного чата');

  final bobKey = await _chatKey(dio, chatId, bobSession.token);
  final fullCipher = base64Decode(rawMessage['content_encrypted'] as String);
  _check(fullCipher.length > 16, 'ciphertext содержит tag');
  final tag = fullCipher.sublist(fullCipher.length - 16);
  final body = fullCipher.sublist(0, fullCipher.length - 16);
  final decrypted = await aes.decrypt(
    SecretBox(
      body,
      nonce: base64Decode(rawMessage['iv'] as String),
      mac: Mac(tag),
    ),
    secretKey: SecretKey(bobKey),
  );
  _check(utf8.decode(decrypted) == 'привет из e2e', 'AES-GCM расшифрован у Bob');

  final bobChatsUnread = await bobApi.fetchChats();
  _check(bobChatsUnread.first.unread == 1, 'у Bob 1 непрочитанное');

  await bobApi.markRead(chatId);
  final readEvent = await _waitForEvent(aliceEvents, 'read');
  _check(readEvent.data['chat_id'] == chatId, 'Alice получила read');
  final bobChatsRead = await bobApi.fetchChats();
  _check(bobChatsRead.first.unread == 0, 'непрочитанные сброшены');

  await bobApi.setPinned(chatId, true);
  _check((await bobApi.fetchChats()).first.isPinned, 'закрепление работает');
  await bobApi.setBlocked(chatId, true);
  _check((await bobApi.fetchChats()).first.isBlocked, 'блокировка работает');
  await bobApi.setBlocked(chatId, false);
  await bobApi.setPinned(chatId, false);

  aliceSocket.dispose();
  bobSocket.dispose();

  stdout.writeln('\nE2E OK: вход, чаты, presence, WS, AES-GCM, read, pin, block');
}

Future<Map<String, dynamic>> _register(
  Dio dio,
  String username,
  String password,
  String displayName,
) async {
  final response = await dio.post(
    '/api/register',
    data: {
      'username': username,
      'password': password,
      'display_name': displayName,
    },
  );
  _check(response.statusCode == 200, 'регистрация $username (${response.data})');
  return (response.data as Map).cast<String, dynamic>();
}

Future<String> _createDirect(Dio dio, String token, String otherId) async {
  final response = await dio.post(
    '/api/chats/direct',
    data: {'other_user_id': otherId},
    options: Options(headers: _auth(token)),
  );
  _check(response.statusCode == 200, 'create direct (${response.data})');
  return (response.data as Map)['chat_id'] as String;
}

Future<List<int>> _chatKey(Dio dio, String chatId, String token) async {
  final response = await dio.get(
    '/api/chats/$chatId/key',
    options: Options(headers: _auth(token)),
  );
  _check(response.statusCode == 200, 'получен ключ чата');
  return base64Decode((response.data as Map)['chat_key'] as String);
}

Map<String, String> _auth(String token) => {'Authorization': 'Bearer $token'};

Future<SocketEvent> _waitForEvent(List<SocketEvent> events, String type) async {
  final completer = Completer<SocketEvent>();
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(deadline)) {
    for (final event in events) {
      if (event.type == type && !completer.isCompleted) {
        completer.complete(event);
        return completer.future;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  _fail('не дождались события $type');
}

Future<void> _withTimeout(Future<void> future, String label) async {
  try {
    await future.timeout(const Duration(seconds: 10));
  } on TimeoutException {
    _fail('таймаут: $label');
  }
}

void _check(bool condition, String label) {
  if (!condition) _fail(label);
  stdout.writeln('  ✓ $label');
}

Never _fail(String label) {
  stderr.writeln('  ✗ $label');
  exit(1);
}
