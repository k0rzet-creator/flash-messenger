import 'package:uuid/uuid.dart';

import '../core/json_utils.dart';

/// Профиль сервера — адрес, название и пароль сервера (если включён).
class ServerProfile {
  const ServerProfile({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.serverPassword,
    required this.createdAt,
    this.lastUsername,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String serverPassword;
  final int createdAt;
  final String? lastUsername;

  String get displayName {
    final value = name.trim();
    if (value.isNotEmpty) return value;
    return Uri.tryParse(baseUrl)?.host ?? baseUrl;
  }

  String? resolveFileUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final prefix = path.startsWith('/') ? '' : '/';
    return '$baseUrl$prefix$path';
  }

  Uri websocketUri(String token) {
    final base = Uri.parse(baseUrl);
    var path = base.path;
    if (path.endsWith('/')) path = path.substring(0, path.length - 1);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '$path/ws',
      queryParameters: {'token': token},
    );
  }

  ServerProfile copyWith({
    String? name,
    String? baseUrl,
    String? serverPassword,
    String? lastUsername,
    bool clearLastUsername = false,
  }) {
    return ServerProfile(
      id: id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      serverPassword: serverPassword ?? this.serverPassword,
      createdAt: createdAt,
      lastUsername: clearLastUsername
          ? null
          : (lastUsername ?? this.lastUsername),
    );
  }

  factory ServerProfile.create({
    required String name,
    required String url,
    String password = '',
  }) {
    final normalized = normalizeBaseUrl(url);
    final host = Uri.tryParse(normalized)?.host ?? normalized;
    final trimmedName = name.trim();
    return ServerProfile(
      id: Uuid().v4(),
      name: trimmedName.isEmpty ? host : trimmedName,
      baseUrl: normalized,
      serverPassword: password,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  factory ServerProfile.fromJson(Map<String, dynamic> json) {
    return ServerProfile(
      id: asString(json['id']),
      name: asString(json['name']),
      baseUrl: asString(json['base_url']),
      serverPassword: asString(json['server_password']),
      createdAt: asInt(
        json['created_at'],
        DateTime.now().millisecondsSinceEpoch,
      ),
      lastUsername: asStringOrNull(json['last_username']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'base_url': baseUrl,
    'server_password': serverPassword,
    'created_at': createdAt,
    'last_username': lastUsername,
  };

  /// Приводит адрес к виду `https://host[:port]` без хвостового слэша.
  /// Для localhost и приватных сетей по умолчанию используется http.
  static String normalizeBaseUrl(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return '';

    final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(value);
    if (!hasScheme) {
      final hostPart = value.split('/').first;
      final host = hostPart.split(':').first.toLowerCase();
      final isLocal =
          host == 'localhost' ||
          host == '127.0.0.1' ||
          host.startsWith('10.') ||
          host.startsWith('192.168.') ||
          RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(host);
      value = '${isLocal ? 'http' : 'https'}://$value';
    }

    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return '';

    var result = uri.toString();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}
