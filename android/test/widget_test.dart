import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/models/server_profile.dart';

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

  test('websocketUri строит ws-адрес для http', () {
    final profile = ServerProfile.create(
      name: 'Local',
      url: 'http://192.168.1.10:2212',
    );
    expect(
      profile.websocketUri('abc').toString(),
      'ws://192.168.1.10:2212/ws?token=abc',
    );
  });
}
