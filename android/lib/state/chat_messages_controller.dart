import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/json_utils.dart';
import '../models/message.dart';
import '../services/message_crypto.dart';
import '../services/socket_service.dart';
import 'app_controller.dart';
import 'realtime_events.dart';

class ChatMessagesState {
  const ChatMessagesState({
    required this.messages,
    this.hasMore = false,
    this.sending = false,
  });

  final List<Message> messages;
  final bool hasMore;
  final bool sending;

  ChatMessagesState copyWith({
    List<Message>? messages,
    bool? hasMore,
    bool? sending,
  }) {
    return ChatMessagesState(
      messages: messages ?? this.messages,
      hasMore: hasMore ?? this.hasMore,
      sending: sending ?? this.sending,
    );
  }
}

final chatMessagesProvider = AsyncNotifierProvider.autoDispose
    .family<ChatMessagesController, ChatMessagesState, String>(
      ChatMessagesController.new,
    );

class ChatMessagesController extends AsyncNotifier<ChatMessagesState> {
  ChatMessagesController(this.chatId);

  final String chatId;
  List<int>? _key;

  String? get _myId => ref.read(appControllerProvider).value?.user?.id;

  @override
  Future<ChatMessagesState> build() async {
    final api = ref.read(apiClientProvider);
    if (api == null) throw StateError('Нет активной сессии');

    final subscription = ref
        .read(realtimeEventBusProvider)
        .stream
        .listen(_handleEvent);
    ref.onDispose(subscription.cancel);

    _key = await api.fetchChatKey(chatId);
    final history = await api.fetchMessages(chatId);
    final messages = await Future.wait(history.map(_decrypt));
    unawaited(_markRead());

    return ChatMessagesState(messages: messages);
  }

  Future<void> send(String text, {Message? replyTo}) async {
    final value = state.value;
    final key = _key;
    final api = ref.read(apiClientProvider);
    final body = text.trim();
    if (value == null || key == null || api == null || body.isEmpty) return;

    state = AsyncData(value.copyWith(sending: true));
    try {
      final encrypted = await MessageCrypto.encrypt(key, body);
      final raw = await api.sendMessage(
        chatId: chatId,
        contentEncrypted: encrypted.ciphertext,
        iv: encrypted.iv,
        replyTo: replyTo?.id,
      );
      _append(raw.copyWith(text: body));
    } finally {
      if (ref.mounted) {
        final current = state.value;
        if (current != null) {
          state = AsyncData(current.copyWith(sending: false));
        }
      }
    }
  }

  Future<void> sendFile({
    required String path,
    required String fileName,
    String caption = '',
    Message? replyTo,
    String kind = 'text',
    int duration = 0,
  }) async {
    final value = state.value;
    final key = _key;
    final api = ref.read(apiClientProvider);
    if (value == null || key == null || api == null) return;

    state = AsyncData(value.copyWith(sending: true));
    try {
      final fileId = await api.uploadFile(
        chatId: chatId,
        path: path,
        fileName: fileName,
      );
      final body = caption.trim();
      final encrypted = await MessageCrypto.encrypt(key, body);
      final raw = await api.sendMessage(
        chatId: chatId,
        contentEncrypted: encrypted.ciphertext,
        iv: encrypted.iv,
        fileId: fileId,
        replyTo: replyTo?.id,
        kind: kind,
        duration: duration,
      );
      _append(raw.copyWith(text: body));
    } finally {
      if (ref.mounted) {
        final current = state.value;
        if (current != null) {
          state = AsyncData(current.copyWith(sending: false));
        }
      }
    }
  }

  Future<void> sendSticker(String fileId, {Message? replyTo}) async {
    final value = state.value;
    final key = _key;
    final api = ref.read(apiClientProvider);
    if (value == null || key == null || api == null) return;

    state = AsyncData(value.copyWith(sending: true));
    try {
      final encrypted = await MessageCrypto.encrypt(key, '');
      final raw = await api.sendMessage(
        chatId: chatId,
        contentEncrypted: encrypted.ciphertext,
        iv: encrypted.iv,
        fileId: fileId,
        isSticker: true,
        replyTo: replyTo?.id,
      );
      _append(raw);
    } finally {
      if (ref.mounted) {
        final current = state.value;
        if (current != null) {
          state = AsyncData(current.copyWith(sending: false));
        }
      }
    }
  }

  Future<void> edit(String msgId, String text) async {
    final api = ref.read(apiClientProvider);
    final key = _key;
    final body = text.trim();
    if (api == null || key == null || body.isEmpty) return;
    final encrypted = await MessageCrypto.encrypt(key, body);
    await api.editMessage(
      msgId: msgId,
      contentEncrypted: encrypted.ciphertext,
      iv: encrypted.iv,
    );
    _replaceText(msgId, body);
  }

  Future<void> delete(String msgId) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    await api.deleteMessage(msgId);
    _removeMessage(msgId);
  }

  void _replaceText(String msgId, String text) {
    final current = state.value;
    if (current == null) return;
    final index = current.messages.indexWhere((message) => message.id == msgId);
    if (index < 0) return;
    final list = [...current.messages];
    list[index] = list[index].copyWith(text: text);
    state = AsyncData(current.copyWith(messages: list));
  }

  Future<void> react(String msgId, String emoji) async {    final api = ref.read(apiClientProvider);
    final value = state.value;
    if (api == null || value == null) return;
    final current = value.messages.firstWhereOrNull(
      (message) => message.id == msgId,
    );
    final mine = current?.reactions.firstWhereOrNull(
      (reaction) => reaction.isMine(_myId),
    );
    final next = mine?.emoji == emoji ? '' : emoji;
    try {
      final reactions = await api.reactToMessage(msgId: msgId, emoji: next);
      final index = value.messages.indexWhere((message) => message.id == msgId);
      if (index < 0) return;
      final latest = state.value;
      if (latest == null) return;
      final list = [...latest.messages];
      list[index] = list[index].copyWith(reactions: reactions);
      state = AsyncData(latest.copyWith(messages: list));
    } catch (_) {
      // Реакции не критичны для чтения переписки.
    }
  }

  Future<Message> _decrypt(Message message) async {
    final key = _key;
    if (key == null) return message;
    try {
      final text = await MessageCrypto.decrypt(
        key,
        ciphertext: message.contentEncrypted,
        iv: message.iv,
      );
      return message.copyWith(text: text);
    } catch (_) {
      return message.copyWith(decryptionFailed: true);
    }
  }

  void _handleEvent(SocketEvent event) {
    if (!ref.mounted) return;
    switch (event.type) {
      case 'message':
        final raw = event.data['message'];
        if (raw is Map) {
          final message = Message.fromJson(raw.cast<String, dynamic>());
          if (message.chatId == chatId) unawaited(_addIncoming(message));
        }
      case 'message_edited':
        final msgId = asString(event.data['msg_id']);
        final ciphertext = asString(event.data['content_encrypted']);
        final iv = asString(event.data['iv']);
        if (msgId.isNotEmpty && ciphertext.isNotEmpty) {
          unawaited(_editIncoming(msgId, ciphertext, iv));
        }
      case 'message_deleted':
        final msgId = asString(event.data['msg_id']);
        if (msgId.isNotEmpty) _removeMessage(msgId);
      case 'message_reaction':
        if (asString(event.data['chat_id']) == chatId) {
          final msgId = asString(event.data['msg_id']);
          final raw = event.data['reactions'];
          if (msgId.isNotEmpty && raw is List) {
            _applyReactions(
              msgId,
              raw
                  .whereType<Map>()
                  .map(
                    (item) =>
                        MessageReaction.fromJson(item.cast<String, dynamic>()),
                  )
                  .toList(growable: false),
            );
          }
        }
    }
  }

  void _applyReactions(String msgId, List<MessageReaction> reactions) {
    final current = state.value;
    if (current == null) return;
    final index = current.messages.indexWhere((item) => item.id == msgId);
    if (index < 0) return;
    final list = [...current.messages];
    list[index] = list[index].copyWith(reactions: reactions);
    state = AsyncData(current.copyWith(messages: list));
  }

  Future<void> _addIncoming(Message message) async {
    if (state.value?.messages.any((item) => item.id == message.id) ?? false) {
      return;
    }
    final decrypted = await _decrypt(message);
    if (!ref.mounted) return;
    _append(decrypted);
    if (decrypted.senderId != _myId) unawaited(_markRead());
  }

  Future<void> _editIncoming(String msgId, String ciphertext, String iv) async {
    final value = state.value;
    if (value == null) return;
    final index = value.messages.indexWhere((message) => message.id == msgId);
    if (index < 0) return;
    final raw = Message.fromJson({
      'id': msgId,
      'chat_id': chatId,
      'sender_id': value.messages[index].senderId,
      'content_encrypted': ciphertext,
      'iv': iv,
      'created_at': value.messages[index].createdAt,
    });
    final decrypted = await _decrypt(raw);
    final current = state.value;
    if (current == null) return;
    final list = [...current.messages];
    final currentIndex = list.indexWhere((message) => message.id == msgId);
    if (currentIndex >= 0) {
      list[currentIndex] = list[currentIndex].copyWith(
        text: decrypted.text,
        decryptionFailed: decrypted.decryptionFailed,
      );
    }
    state = AsyncData(current.copyWith(messages: list));
  }

  void _append(Message message) {
    final current = state.value;
    if (current == null) return;
    if (current.messages.any((item) => item.id == message.id)) return;
    final messages = [...current.messages, message]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    state = AsyncData(current.copyWith(messages: messages));
  }

  void _removeMessage(String msgId) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        messages: current.messages.where((item) => item.id != msgId).toList(),
      ),
    );
  }

  Future<void> _markRead() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    try {
      await api.markRead(chatId);
    } catch (_) {
      // Прочтение не критично для показа переписки.
    }
  }
}
