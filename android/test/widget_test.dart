import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/models/message.dart';
import 'package:messenger/models/server_profile.dart';
import 'package:messenger/models/sticker.dart';

void main() {
  group('ServerProfile.normalizeBaseUrl', () {
    test('добавляет https для обычного домена', () {
      expect(
        ServerProfile.normalizeBaseUrl('flash-msg.site'),
        'https://flash-msg.site',
      );
    });

    test('убирает хвостовой слэш', () {
      expect(
        ServerProfile.normalizeBaseUrl('https://flash-msg.site/'),
        'https://flash-msg.site',
      );
    });

    test('сохраняет http для localhost', () {
      expect(
        ServerProfile.normalizeBaseUrl('localhost:2212'),
        'http://localhost:2212',
      );
    });

    test('сохраняет http для приватной сети', () {
      expect(
        ServerProfile.normalizeBaseUrl('192.168.1.10:2212'),
        'http://192.168.1.10:2212',
      );
    });

    test('сохраняет явную схему http', () {
      expect(
        ServerProfile.normalizeBaseUrl('http://example.com:8080/'),
        'http://example.com:8080',
      );
    });

    test('возвращает пустую строку для пустого ввода', () {
      expect(ServerProfile.normalizeBaseUrl('   '), '');
    });
  });

  test('websocketUri строит wss-адрес для https', () {
    final profile = ServerProfile.create(
      name: 'Flash',
      url: 'https://flash-msg.site',
    );
    expect(
      profile.websocketUri('token').toString(),
      'wss://flash-msg.site/ws?token=token',
    );
  });

  test('Message разбирает реакции и ответы', () {
    final message = Message.fromJson({
      'id': 'm1',
      'chat_id': 'c1',
      'sender_id': 'u1',
      'sender_username': 'alpha',
      'content_encrypted': 'AA==',
      'iv': 'BB==',
      'created_at': 123,
      'reply_to': 'm0',
      'is_sticker': 1,
      'reactions': [
        {
          'emoji': '🔥',
          'count': 2,
          'users': ['u1', 'u2'],
        },
      ],
    });
    expect(message.replyTo, 'm0');
    expect(message.isSticker, isTrue);
    expect(message.reactions.single.emoji, '🔥');
    expect(message.reactions.single.count, 2);
    expect(message.reactions.single.isMine('u2'), isTrue);
    expect(message.copyWith(reactions: const []).reactions, isEmpty);
  });

  test('StickerPack разбирает стикеры и подписку', () {
    final pack = StickerPack.fromJson({
      'id': 'p1',
      'name': 'Cats',
      'creator_id': 'u1',
      'is_mine': false,
      'is_subscribed': true,
      'stickers': [
        {'id': 's1', 'file_id': 'f1'},
        {'id': 's2'},
      ],
    });
    expect(pack.name, 'Cats');
    expect(pack.isSubscribed, isTrue);
    expect(pack.isMine, isFalse);
    expect(pack.stickers.map((item) => item.fileId), ['f1']);
  });
}
