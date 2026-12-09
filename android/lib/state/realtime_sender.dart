import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/socket_service.dart';

/// Доступ к активному WebSocket для отправки сигналов (звонки, typing).
/// Соединением владеет [ChatsController], здесь только ссылка на него.
final realtimeSenderProvider = NotifierProvider<RealtimeSender, SocketService?>(
  RealtimeSender.new,
);

class RealtimeSender extends Notifier<SocketService?> {
  @override
  SocketService? build() => null;

  void attach(SocketService socket) {
    state = socket;
  }

  void detach(SocketService socket) {
    if (identical(state, socket)) state = null;
  }

  bool send(Map<String, dynamic> payload) => state?.send(payload) ?? false;
}
