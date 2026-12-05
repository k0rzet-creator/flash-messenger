import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/errors.dart';
import 'package:messenger/models/chat.dart';

void main() {
  group('Chat.fromJson', () {
    test('разбирает личный чат с собеседником', () {
      final chat = Chat.fromJson({
        'id': 'c1',
        'type': 'direct',
        'created_at': 1700000000000,
        'last_read_at': 1700000001000,
        'is_pinned': 1,
        'is_blocked': 0,
        'role': 'member',
        'is_muted': 0,
        'unread': 3,
        'other_user': {
          'id': 'u1',
          'username': 'alice',
          'display_name': 'Alice',
          'last_seen': 1700000002000,
          'avatar_url': '/uploads/a.png',
        },
      });

      expect(chat.isDirect, isTrue);
      expect(chat.title, 'Alice');
      expect(chat.unread, 3);
      expect(chat.isPinned, isTrue);
      expect(chat.isBlocked, isFalse);
      expect(chat.displayAvatarUrl, '/uploads/a.png');
      expect(chat.sortTimestamp, 1700000000000);
    });

    test('для группы использует название и тип', () {
      final chat = Chat.fromJson({
        'id': 'c2',
        'type': 'group',
        'name': 'Команда',
        'created_at': 1700000000000,
        'unread': 0,
      });

      expect(chat.isDirect, isFalse);
      expect(chat.title, 'Команда');
      expect(chat.typeLabel, 'Группа');
    });

    test('подставляет название по типу, если имя пустое', () {
      final channel = Chat.fromJson({
        'id': 'c3',
        'type': 'channel',
        'name': '',
        'created_at': 1,
      });
      expect(channel.title, 'Канал');
    });
  });

  group('ApiException', () {
    test('401 считается истёкшей сессией', () {
      const error = ApiException('Требуется авторизация', statusCode: 401);
      expect(error.isUnauthorized, isTrue);
    });

    test('no_token считается истёкшей сессией', () {
      const error = ApiException(
        'Нет токена',
        code: 'no_token',
        statusCode: 401,
      );
      expect(error.isUnauthorized, isTrue);
    });

    test('invalid_credentials не считается истёкшей сессией', () {
      const error = ApiException(
        'Неверный логин или пароль',
        code: 'invalid_credentials',
        statusCode: 401,
      );
      expect(error.isUnauthorized, isFalse);
    });

    test('человекочитаемые тексты по кодам', () {
      expect(
        humanizeApiError(code: 'invalid_credentials'),
        'Неверный логин или пароль',
      );
      expect(
        humanizeApiError(code: 'invalid_server_password'),
        'Неверный пароль сервера',
      );
      expect(humanizeApiError(code: 'captcha_failed'), contains('капчу'));
    });
  });
}
