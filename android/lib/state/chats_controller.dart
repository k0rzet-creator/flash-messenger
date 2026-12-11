import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors.dart';
import '../core/json_utils.dart';
import '../core/notifications.dart';
import '../models/chat.dart';
import '../services/socket_service.dart';
import 'app_controller.dart';
import 'presence.dart';
import 'realtime_events.dart';
import 'realtime_sender.dart';

final chatsControllerProvider =
    AsyncNotifierProvider<ChatsController, List<Chat>>(ChatsController.new);

class ChatsController extends AsyncNotifier<List<Chat>> {
  SocketService? _socket;
  Timer? _refreshTimer;

  @override
  Future<List<Chat>> build() async {
    // Слушаем только идентификатор профиля и токен, чтобы смена данных
    // пользователя не пересоздавала WebSocket.
    final session = ref.watch(
      appControllerProvider.select(
        (value) => (value.value?.activeProfileId, value.value?.token),
      ),
    );
    final token = session.$2;
    final profile = ref.read(appControllerProvider).value?.activeProfile;

    if (profile == null || token == null) {
      return const [];
    }

    late final SocketService socket;
    socket = SocketService(
      uri: profile.websocketUri(token),
      onEvent: _handleEvent,
      onStatus: (status) {
        if (!ref.mounted || !identical(_socket, socket)) return;
        ref.read(realtimeStatusProvider.notifier).set(switch (status) {
          SocketStatus.connected => RealtimeStatus.online,
          SocketStatus.connecting => RealtimeStatus.connecting,
          SocketStatus.disconnected => RealtimeStatus.offline,
        });
      },
      onAuthError: _verifySession,
    );
    _socket = socket;
    ref.onDispose(() {
      socket.dispose();
      _refreshTimer?.cancel();
      _refreshTimer = null;
      ref.read(realtimeSenderProvider.notifier).detach(socket);
      if (identical(_socket, socket)) _socket = null;
      ref.read(presenceProvider.notifier).reset();
      ref.read(realtimeStatusProvider.notifier).set(RealtimeStatus.offline);
    });

    // Подключаемся после завершения текущего цикла построения провайдера.
    Future.microtask(() {
      if (!ref.mounted || !identical(_socket, socket)) return;
      ref.read(realtimeSenderProvider.notifier).attach(socket);
      socket.connect();
    });

    final api = ref.read(apiClientProvider);
    if (api == null) return const [];
    try {
      final chats = await api.fetchChats();
      return _sortChats(chats);
    } catch (error) {
      if (error is ApiException && error.isUnauthorized) {
        await ref.read(appControllerProvider.notifier).sessionExpired();
      }
      rethrow;
    }
  }

  Future<void> refresh() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    if (ref.read(realtimeStatusProvider) == RealtimeStatus.offline) {
      _socket?.connect();
    }
    try {
      final chats = await api.fetchChats();
      if (!ref.mounted) return;
      state = AsyncData(_sortChats(chats));
    } catch (error) {
      if (error is ApiException && error.isUnauthorized) {
        await ref.read(appControllerProvider.notifier).sessionExpired();
      }
      if (ref.mounted && !state.hasValue) {
        state = AsyncError(error, StackTrace.current);
      }
      rethrow;
    }
  }

  Future<void> markRead(Chat chat) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    try {
      await api.markRead(chat.id);
    } catch (_) {
      return;
    }
    _updateChat(chat.id, (item) => item.copyWith(unread: 0));
  }

  Future<void> togglePinned(Chat chat) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    final next = !chat.isPinned;
    await api.setPinned(chat.id, next);
    _updateChat(chat.id, (item) => item.copyWith(isPinned: next));
  }

  Future<void> toggleBlocked(Chat chat) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    final next = !chat.isBlocked;
    await api.setBlocked(chat.id, next);
    _updateChat(chat.id, (item) => item.copyWith(isBlocked: next));
  }

  void _handleEvent(SocketEvent event) {
    if (!ref.mounted) return;
    ref.read(realtimeEventBusProvider).add(event);
    switch (event.type) {
      case 'presence':
        final userId = asString(event.data['user_id']);
        if (userId.isEmpty) return;
        if (asString(event.data['status']) == 'online') {
          ref.read(presenceProvider.notifier).setOnline(userId);
        } else {
          ref.read(presenceProvider.notifier).setOffline(userId);
        }
      case 'message':
        _handleMessage(event.data);
      case 'read':
        final chatId = asString(event.data['chat_id']);
        final me = ref.read(appControllerProvider).value?.user?.id;
        if (chatId.isNotEmpty &&
            me != null &&
            asString(event.data['user_id']) == me) {
          _updateChat(chatId, (chat) => chat.copyWith(unread: 0));
        }
      case 'chat_deleted':
        final chatId = asString(event.data['chat_id']);
        if (chatId.isNotEmpty) _removeChat(chatId);
      case 'chat_updated':
        _scheduleRefresh();
    }
  }

  void _handleMessage(Map<String, dynamic> data) {
    final raw = data['message'];
    if (raw is! Map) return;
    final message = raw.cast<String, dynamic>();
    final chatId = asString(message['chat_id']);
    if (chatId.isEmpty) return;

    final current = state.value;
    if (current == null) return;
    final chat = current.firstWhereOrNull((item) => item.id == chatId);
    if (chat == null) {
      _scheduleRefresh();
      return;
    }

    final senderId = asString(message['sender_id']);
    final me = ref.read(appControllerProvider).value?.user?.id;
    final createdAt = asInt(message['created_at']);
    final unread = senderId.isNotEmpty && senderId != me
        ? chat.unread + 1
        : chat.unread;

    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (senderId.isNotEmpty &&
        senderId != me &&
        !chat.isMuted &&
        lifecycle != AppLifecycleState.resumed) {
      final kind = asString(message['kind'], 'text');
      final body = kind == 'voice'
          ? 'Голосовое сообщение'
          : kind == 'video_note'
          ? 'Видеосообщение'
          : asInt(message['is_sticker']) == 1
          ? 'Стикер'
          : message['file_id'] != null
          ? 'Файл'
          : 'Новое сообщение';
      NotificationService.showMessage(
        title: chat.title,
        body: body,
        id: (createdAt > 0 ? createdAt : DateTime.now().millisecondsSinceEpoch)
            .remainder(100000),
      );
    }

    _updateChat(
      chatId,
      (item) => item.copyWith(
        unread: unread,
        lastActivityAt: createdAt > 0
            ? createdAt
            : DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 350), () {
      if (!ref.mounted) return;
      refresh().catchError((Object _) {});
    });
  }

  Future<void> _verifySession() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    try {
      await api.me();
    } catch (error) {
      if (error is ApiException && error.isUnauthorized) {
        await ref.read(appControllerProvider.notifier).sessionExpired();
      }
    }
  }

  void _updateChat(String chatId, Chat Function(Chat chat) update) {
    final current = state.value;
    if (current == null) return;
    final list = [...current];
    final index = list.indexWhere((chat) => chat.id == chatId);
    if (index < 0) return;
    list[index] = update(list[index]);
    state = AsyncData(_sortChats(list));
  }

  void _removeChat(String chatId) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(_sortChats(current.where((chat) => chat.id != chatId)));
  }
}

List<Chat> _sortChats(Iterable<Chat> chats) {
  final list = chats.toList(growable: false);
  list.sort((a, b) {
    if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
    return b.sortTimestamp.compareTo(a.sortTimestamp);
  });
  return list;
}
