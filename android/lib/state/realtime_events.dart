import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/socket_service.dart';

/// Общая шина WebSocket-событий: чат слушает её, не открывая второе
/// соединение. ChatsController кладёт сюда все события.
final realtimeEventBusProvider = Provider<StreamController<SocketEvent>>((ref) {
  final controller = StreamController<SocketEvent>.broadcast();
  ref.onDispose(controller.close);
  return controller;
});
