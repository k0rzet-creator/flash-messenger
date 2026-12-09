import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

enum SocketStatus { disconnected, connecting, connected }

class SocketEvent {
  const SocketEvent(this.type, this.data);

  final String type;
  final Map<String, dynamic> data;

  static SocketEvent? tryParse(Object? raw) {
    if (raw is! String) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final type = map['type'];
      if (type is! String || type.isEmpty) return null;
      return SocketEvent(type, map);
    } catch (_) {
      return null;
    }
  }
}

/// WebSocket с автоматическим переподключением и экспоненциальной задержкой.
class SocketService {
  SocketService({
    required this.uri,
    required this.onEvent,
    required this.onStatus,
    this.onAuthError,
  });

  final Uri uri;
  final void Function(SocketEvent event) onEvent;
  final void Function(SocketStatus status) onStatus;
  final void Function()? onAuthError;

  final Random _random = Random();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retryTimer;
  SocketStatus _status = SocketStatus.disconnected;
  int _attempt = 0;
  bool _disposed = false;

  void connect() {
    if (_disposed || _channel != null) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _setStatus(SocketStatus.connecting);

    final channel = IOWebSocketChannel.connect(
      uri,
      pingInterval: const Duration(seconds: 25),
      connectTimeout: const Duration(seconds: 12),
    );
    _channel = channel;

    channel.ready
        .then((_) {
          if (_disposed || !identical(_channel, channel)) return;
          _attempt = 0;
          _setStatus(SocketStatus.connected);
        })
        .catchError((Object _) {
          _handleClosed(channel);
        });

    _subscription = channel.stream.listen(
      (raw) {
        final event = SocketEvent.tryParse(raw);
        if (event != null) onEvent(event);
      },
      onError: (Object _) => _handleClosed(channel),
      onDone: () => _handleClosed(channel),
      cancelOnError: false,
    );
  }

  void _handleClosed(WebSocketChannel channel) {
    if (_disposed || !identical(_channel, channel)) return;
    final closeCode = channel.closeCode;
    _channel = null;
    _subscription?.cancel();
    _subscription = null;
    _setStatus(SocketStatus.disconnected);

    if (closeCode == 1008) {
      // Неверный/отозванный токен, бан или лимит подключений.
      onAuthError?.call();
      return;
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _retryTimer?.cancel();
    final exponent = min(_attempt, 4);
    final seconds = min(30, 1 << exponent);
    final jitter = _random.nextInt(400);
    _attempt = min(_attempt + 1, 10);
    _retryTimer = Timer(
      Duration(seconds: seconds, milliseconds: jitter),
      connect,
    );
  }

  /// Отправляет JSON-событие, если соединение открыто.
  bool send(Map<String, dynamic> payload) {
    final channel = _channel;
    if (_status != SocketStatus.connected || channel == null) return false;
    try {
      channel.sink.add(jsonEncode(payload));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _setStatus(SocketStatus status) {
    if (_status == status) return;
    _status = status;
    onStatus(status);
  }

  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _subscription?.cancel();
    _subscription = null;
    final channel = _channel;
    _channel = null;
    channel?.sink.close();
    _setStatus(SocketStatus.disconnected);
  }
}
