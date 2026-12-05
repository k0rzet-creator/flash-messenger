import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// AES-GCM как в веб-клиенте: 12-байтовый nonce, тег дописан в конец
/// ciphertext, оба значения передаются в base64.
abstract final class MessageCrypto {
  static final AesGcm _aes = AesGcm.with256bits();

  static Future<({String ciphertext, String iv})> encrypt(
    List<int> key,
    String text,
  ) async {
    final nonce = _aes.newNonce();
    final box = await _aes.encrypt(
      utf8.encode(text),
      secretKey: SecretKey(key),
      nonce: nonce,
    );
    return (
      ciphertext: base64Encode([...box.cipherText, ...box.mac.bytes]),
      iv: base64Encode(nonce),
    );
  }

  static Future<String> decrypt(
    List<int> key, {
    required String ciphertext,
    required String iv,
  }) async {
    final bytes = base64Decode(ciphertext);
    if (bytes.length < 16) throw const FormatException('bad_ciphertext');
    final tag = bytes.sublist(bytes.length - 16);
    final body = bytes.sublist(0, bytes.length - 16);
    final plain = await _aes.decrypt(
      SecretBox(body, nonce: base64Decode(iv), mac: Mac(tag)),
      secretKey: SecretKey(key),
    );
    return utf8.decode(plain);
  }
}
