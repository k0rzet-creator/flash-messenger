import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/models/message.dart';
import 'package:messenger/services/message_crypto.dart';

void main() {
  final key = List<int>.generate(32, (index) => index);

  test('Message.fromJson разбирает сообщение', () {
    final message = Message.fromJson({
      'id': 'm1',
      'chat_id': 'c1',
      'sender_id': 'u1',
      'sender_username': 'alice',
      'content_encrypted': 'abc',
      'iv': 'def',
      'created_at': 123,
      'is_sticker': 1,
    });

    expect(message.id, 'm1');
    expect(message.chatId, 'c1');
    expect(message.senderId, 'u1');
    expect(message.isSticker, isTrue);
    expect(message.createdAt, 123);
  });

  test('AES-GCM шифрует и расшифровывает текст', () async {
    final encrypted = await MessageCrypto.encrypt(key, 'привет');
    final text = await MessageCrypto.decrypt(
      key,
      ciphertext: encrypted.ciphertext,
      iv: encrypted.iv,
    );

    expect(text, 'привет');
    expect(encrypted.ciphertext, isNot(contains('привет')));
  });

  test('AES-GCM не расшифровывается чужим ключом', () async {
    final encrypted = await MessageCrypto.encrypt(key, 'секрет');
    final wrongKey = List<int>.generate(32, (index) => 255 - index);

    await expectLater(
      MessageCrypto.decrypt(
        wrongKey,
        ciphertext: encrypted.ciphertext,
        iv: encrypted.iv,
      ),
      throwsA(anything),
    );
  });
}
