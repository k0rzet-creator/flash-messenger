import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/user_name_style.dart';
import '../models/chat.dart';
import '../models/message.dart';
import '../models/sticker.dart';
import '../state/app_controller.dart';
import '../state/appearance_controller.dart';
import '../state/call_controller.dart';
import '../state/chat_messages_controller.dart';
import '../state/chats_controller.dart';
import '../state/presence.dart';
import '../state/realtime_events.dart';
import '../state/realtime_sender.dart';
import '../services/socket_service.dart';
import '../core/json_utils.dart';
import '../widgets/user_avatar.dart';
import '../widgets/video_note_recorder.dart';
import 'media_viewer_screen.dart';

final _fileBytesProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, fileId) async {
    final api = ref.watch(apiClientProvider);
    if (api == null) throw StateError('Нет активной сессии');
    return api.downloadFile(fileId);
  },
);

const _quickReactions = ['❤️', '🔥', '😂', '👍', '😮', '😢'];

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.chatId, this.chat});

  final String chatId;
  final Chat? chat;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _timeFormat = DateFormat('HH:mm');
  int _lastMessageCount = 0;
  bool _hasText = false;
  Message? _replyTo;
  String? _typingName;
  Timer? _typingClear;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<SocketEvent>? _typingSub;
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _recordTimer;
  bool _recording = false;
  int _recordSeconds = 0;
  bool _recordLocked = false;
  bool _recordCancelArmed = false;
  Offset _holdStart = Offset.zero;
  String _composerMode = 'voice';
  bool _stickersOpen = false;

  Chat? get _chat {
    if (widget.chat != null) return widget.chat;
    final chats = ref.watch(chatsControllerProvider).value;
    return chats?.firstWhereOrNull((chat) => chat.id == widget.chatId);
  }

  @override
  void initState() {
    super.initState();
    _textController.addListener(_onTextChanged);
    _typingSub = ref.read(realtimeEventBusProvider).stream.listen((event) {
      if (event.type != 'typing') return;
      if (asString(event.data['chat_id']) != widget.chatId) return;
      final name = asString(event.data['username']);
      if (name.isEmpty) return;
      final me = ref.read(appControllerProvider).value?.user?.username;
      if (name == me) return;
      if (!mounted) return;
      setState(() => _typingName = name);
      _typingClear?.cancel();
      _typingClear = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _typingName = null);
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final chat =
          widget.chat ??
          ref
              .read(chatsControllerProvider)
              .value
              ?.firstWhereOrNull((item) => item.id == widget.chatId);
      if (chat != null) {
        ref.read(chatsControllerProvider.notifier).markRead(chat);
      }
    });
  }

  @override
  void dispose() {
    _textController
      ..removeListener(_onTextChanged)
      ..dispose();
    _scrollController.dispose();
    _typingSub?.cancel();
    _typingClear?.cancel();
    _recordTimer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = _textController.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
    if (!hasText) return;
    final now = DateTime.now();
    if (now.difference(_lastTypingSent).inMilliseconds > 1500) {
      _lastTypingSent = now;
      ref
          .read(realtimeSenderProvider)
          ?.send({'type': 'typing', 'chat_id': widget.chatId});
    }
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    final notifier = ref.read(chatMessagesProvider(widget.chatId).notifier);
    final reply = _replyTo;
    _textController.clear();
    setState(() => _replyTo = null);
    try {
      await notifier.send(text, replyTo: reply);
    } catch (error) {
      if (!mounted) return;
      _textController.text = text;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _sendFile(
    String path,
    String fileName, {
    String kind = 'text',
    int duration = 0,
  }) async {
    final notifier = ref.read(chatMessagesProvider(widget.chatId).notifier);
    final caption = _textController.text;
    final reply = _replyTo;
    if (kind == 'text') _textController.clear();
    setState(() => _replyTo = null);
    try {
      await notifier.sendFile(
        path: path,
        fileName: fileName,
        caption: caption,
        replyTo: reply,
        kind: kind,
        duration: duration,
      );
    } catch (error) {
      if (!mounted) return;
      if (kind == 'text') _textController.text = caption;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _startVoice() async {
    if (_recording) return;
    try {
      if (!await _recorder.hasPermission()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('Нет доступа к микрофону', 'Microphone access is denied'),
            ),
          ),
        );
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 96000),
        path: path,
      );
      if (!mounted) return;
      setState(() {
        _recording = true;
        _recordSeconds = 0;
        _recordLocked = false;
        _recordCancelArmed = false;
        _stickersOpen = false;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordSeconds += 1);
        if (_recordSeconds >= 300) _stopVoice(send: true);
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Не удалось начать запись: $error', 'Could not start recording: $error'),
          ),
        ),
      );
    }
  }

  Future<void> _stopVoice({required bool send}) async {
    if (!_recording) return;
    final seconds = _recordSeconds;
    _recordTimer?.cancel();
    _recordTimer = null;
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recordSeconds = 0;
      _recordLocked = false;
      _recordCancelArmed = false;
    });
    if (path == null) return;
    if (!send || seconds < 1) {
      try {
        await File(path).delete();
      } catch (_) {}
      return;
    }
    await _sendFile(
      path,
      File(path).uri.pathSegments.last,
      kind: 'voice',
      duration: seconds * 1000,
    );
  }

  void _onTrailingTap() {
    if (_recording || !_hasText) return;
    setState(() {
      _composerMode = _composerMode == 'voice' ? 'video' : 'voice';
    });
  }

  void _onHoldStart(LongPressStartDetails details) {
    if (_composerMode == 'video') {
      _openVideoNote();
      return;
    }
    _holdStart = details.globalPosition;
    _startVoice();
  }

  void _onHoldMove(LongPressMoveUpdateDetails details) {
    if (!_recording || _recordLocked) return;
    final delta = details.globalPosition - _holdStart;
    if (delta.dy < -64) {
      setState(() {
        _recordLocked = true;
        _recordCancelArmed = false;
      });
      return;
    }
    final cancel = delta.dx < -64;
    if (cancel != _recordCancelArmed) {
      setState(() => _recordCancelArmed = cancel);
    }
  }

  void _onHoldEnd(LongPressEndDetails details) {
    if (!_recording || _recordLocked) return;
    _stopVoice(send: !_recordCancelArmed);
  }

  void _onHoldCancel() {
    if (_recording && !_recordLocked) _stopVoice(send: false);
  }

  Future<void> _openVideoNote() async {
    if (_recording) return;
    FocusScope.of(context).unfocus();
    final result = await Navigator.of(context).push<VideoNoteResult>(
      MaterialPageRoute<VideoNoteResult>(
        fullscreenDialog: true,
        builder: (_) => const VideoNoteRecorderPage(),
      ),
    );
    if (result == null || !mounted) return;
    await _sendFile(
      result.path,
      'note-${DateTime.now().millisecondsSinceEpoch}.mp4',
      kind: 'video_note',
      duration: result.durationMs,
    );
  }

  Future<void> _openAttachMenu() async {
    final scheme = Theme.of(context).colorScheme;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: scheme.surfaceContainerHigh,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _AttachAction(
                icon: Icons.photo_library_outlined,
                label: tr('Галерея', 'Gallery'),
                onTap: () => Navigator.of(sheetContext).pop('gallery'),
              ),
              _AttachAction(
                icon: Icons.insert_drive_file_outlined,
                label: tr('Файл', 'File'),
                onTap: () => Navigator.of(sheetContext).pop('file'),
              ),
              _AttachAction(
                icon: Icons.photo_camera_outlined,
                label: tr('Камера', 'Camera'),
                onTap: () => Navigator.of(sheetContext).pop('camera'),
              ),
              _AttachAction(
                icon: Icons.videocam_outlined,
                label: tr('Видео', 'Video'),
                onTap: () => Navigator.of(sheetContext).pop('video'),
              ),
            ],
          ),
        ),
      ),
    );
    switch (choice) {
      case 'gallery':
        await _pickImage(ImageSource.gallery);
      case 'camera':
        await _pickImage(ImageSource.camera);
      case 'video':
        await _pickVideo();
      case 'file':
        await _pickFile();
    }
  }

  Future<void> _pickVideo() async {
    try {
      final picked = await ImagePicker().pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: 5),
      );
      if (picked == null) return;
      await _sendFile(picked.path, picked.name);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 2048,
      );
      if (picked == null) return;
      await _sendFile(picked.path, picked.name);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFile();
    if (picked == null) return;
    final path = await _materialize(picked);
    if (path == null) return;
    await _sendFile(path, picked.name);
  }

  Future<String?> _materialize(PlatformFile file) async {
    if (file.path != null) return file.path;
    try {
      final dir = await getTemporaryDirectory();
      final target = File('${dir.path}/${file.name}');
      await target.writeAsBytes(await file.readAsBytes(), flush: true);
      return target.path;
    } catch (_) {
      return null;
    }
  }

  void _toggleStickers() {
    FocusScope.of(context).unfocus();
    setState(() => _stickersOpen = !_stickersOpen);
  }

  Future<void> _openStickerPack(String fileId) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FlashColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _StickerPackSheet(fileId: fileId, chatId: widget.chatId),
    );
  }

  void _openMedia(Message message) {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    final messages =
        ref.read(chatMessagesProvider(widget.chatId)).value?.messages ??
        const <Message>[];
    var media = messages.where((item) => item.isMediaAttachment).toList();
    var index = media.indexWhere((item) => item.fileId == message.fileId);
    if (index < 0) {
      media = [message];
      index = 0;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MediaViewerScreen(
          api: api,
          initialIndex: index < 0 ? 0 : index,
          items: media
              .map(
                (item) => MediaViewerItem(
                  fileId: item.fileId!,
                  isVideo: item.isVideoAttachment,
                  name: item.fileName,
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }

  Future<void> _editMessage(Message message) async {
    final controller = TextEditingController(text: message.text);
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Изменить сообщение'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: null,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Текст сообщения'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (text == null || text.isEmpty || text == message.text) return;
    try {
      await ref
          .read(chatMessagesProvider(widget.chatId).notifier)
          .edit(message.id, text);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _deleteMessage(Message message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить сообщение?'),
        content: const Text('Сообщение исчезнет у всех участников чата.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: FlashColors.red,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(chatMessagesProvider(widget.chatId).notifier)
          .delete(message.id);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  Future<void> _showMessageActions(Message message, bool isMine) async {
    final notifier = ref.read(chatMessagesProvider(widget.chatId).notifier);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FlashColors.surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: _quickReactions.map((emoji) {
                  final active = message.reactions.any(
                    (reaction) =>
                        reaction.emoji == emoji &&
                        reaction.isMine(
                          ref.read(appControllerProvider).value?.user?.id,
                        ),
                  );
                  return InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      notifier.react(message.id, emoji);
                    },
                    child: Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: active
                            ? FlashTheme.selectedFill(context)
                            : Theme.of(context).colorScheme.surfaceContainerHigh,
                      ),
                      child: Text(emoji, style: const TextStyle(fontSize: 20)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.reply_rounded),
                title: const Text('Ответить'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  setState(() => _replyTo = message);
                },
              ),
              if (isMine && message.canEdit)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.edit_rounded),
                  title: const Text('Изменить'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _editMessage(message);
                  },
                ),
              if (isMine)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: FlashColors.red,
                  ),
                  title: const Text(
                    'Удалить',
                    style: TextStyle(color: FlashColors.red),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _deleteMessage(message);
                  },
                ),
              if (!isMine && message.senderUsername.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline_rounded),
                  title: const Text('Открыть профиль'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/users/${message.senderUsername}');
                  },
                ),
              if (message.text.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text('Копировать текст'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Clipboard.setData(ClipboardData(text: message.text));
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _startCall(bool video) {
    final chat = _chat;
    if (chat == null || chat.otherUser == null) return;
    ref.read(callControllerProvider.notifier).startCall(chat, video: video);
  }

  @override
  Widget build(BuildContext context) {
    final chat = _chat;
    final profile = ref.watch(appControllerProvider).value?.activeProfile;
    final myId = ref.watch(
      appControllerProvider.select((value) => value.value?.user?.id),
    );
    final presence = ref.watch(presenceProvider);
    final appearance =
        ref.watch(appearanceProvider).value ?? const AppearanceState();
    final messagesAsync = ref.watch(chatMessagesProvider(widget.chatId));
    final state = messagesAsync.value;
    final online =
        chat != null &&
        chat.isDirect &&
        chat.otherUser != null &&
        presence.contains(chat.otherUser!.id);
    final avatarUrl = profile?.resolveFileUrl(chat?.displayAvatarUrl);

    final count = state?.messages.length ?? 0;
    if (count != _lastMessageCount) {
      _lastMessageCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToBottom();
      });
    }

    final canPost = chat == null
        ? true
        : !chat.isMuted && (chat.type != 'channel' || chat.role == 'admin');
    final blockedReason = chat == null
        ? null
        : chat.isMuted
        ? tr('Вы не можете писать в этом чате', 'You cannot write in this chat')
        : chat.type == 'channel' && chat.role != 'admin'
        ? tr('В канале пишут только администраторы', 'Only admins can post in channels')
        : null;
    final accent = Theme.of(context).colorScheme.primary;
    final canOpenProfile =
        chat != null && chat.isDirect && chat.otherUser != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: tr('Назад', 'Back'),
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: [
          if (canOpenProfile) ...[
            IconButton(
              tooltip: tr('Аудиозвонок', 'Voice call'),
              onPressed: () => _startCall(false),
              icon: const Icon(Icons.call_rounded),
            ),
            IconButton(
              tooltip: tr('Видеозвонок', 'Video call'),
              onPressed: () => _startCall(true),
              icon: const Icon(Icons.videocam_rounded),
            ),
          ],
          const SizedBox(width: 4),
        ],
        titleSpacing: 0,
        title: chat == null
            ? Text(tr('Чат', 'Chat'))
            : InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: canOpenProfile
                    ? () => context.push('/users/${chat.otherUser!.username}')
                    : (!chat.isSaved
                          ? () => context.push('/chats/${chat.id}/info')
                          : null),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      UserAvatar(
                        name: chat.title,
                        imageUrl: avatarUrl,
                        size: 36,
                        showOnline: chat.isDirect && chat.otherUser != null,
                        online: online,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StyledUserName(
                              chat.title,
                              styleId: chat.isDirect
                                  ? chat.otherUser?.nameStyle
                                  : null,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _typingName != null
                                  ? tr('печатает…', 'typing…')
                                  : chat.isDirect
                                  ? (online
                                        ? appearance.onlineText('в сети', 'online')
                                        : appearance.awayText('не в сети', 'offline'))
                                  : chat.typeLabel,
                              style: TextStyle(
                                color: _typingName != null || online
                                    ? FlashColors.green
                                    : FlashColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
      body: Column(
          children: [
            Expanded(
              child: messagesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _ErrorView(
                  message: error.toString(),
                  onRetry: () =>
                      ref.invalidate(chatMessagesProvider(widget.chatId)),
                ),
                data: (value) {
                  if (value.messages.isEmpty) {
                    return const _EmptyChat();
                  }
                  final byId = {
                    for (final message in value.messages) message.id: message,
                  };
                  final items = value.messages.reversed.toList(growable: false);
                  return ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    padding: EdgeInsets.fromLTRB(
                      12,
                      12,
                      12,
                      MediaQuery.paddingOf(context).top + kToolbarHeight,
                    ),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final message = items[index];
                      final isMine = message.senderId == myId;
                      return _MessageBubble(
                        message: message,
                        isMine: isMine,
                        showSender: chat != null && !chat.isDirect,
                        time: _timeFormat.format(
                          DateTime.fromMillisecondsSinceEpoch(
                            message.createdAt,
                          ),
                        ),
                        replyTo: message.replyTo == null
                            ? null
                            : byId[message.replyTo],
                        myId: myId,
                        onLongPress: () => _showMessageActions(message, isMine),
                        onReply: () => setState(() => _replyTo = message),
                        onReact: (emoji) => ref
                            .read(chatMessagesProvider(widget.chatId).notifier)
                            .react(message.id, emoji),
                        onSenderTap: message.senderUsername.isEmpty
                            ? null
                            : () => context.push(
                                '/users/${message.senderUsername}',
                              ),
                        onStickerTap: () => _openStickerPack(message.fileId!),
                        onMediaTap: () => _openMedia(message),
                      );
                    },
                  );
                },
              ),
            ),
            _Composer(
              controller: _textController,
              enabled: canPost,
              sending: state?.sending ?? false,
              hint: blockedReason ?? tr('Сообщение', 'Message'),
              canSend: _hasText,
              accent: accent,
              replyTo: _replyTo,
              onCancelReply: () => setState(() => _replyTo = null),
              onSend: _send,
              onAttach: _openAttachMenu,
              onStickers: _toggleStickers,
              stickersOpen: _stickersOpen,
              voiceMode: _composerMode,
              recording: _recording,
              recordLocked: _recordLocked,
              recordCancelArmed: _recordCancelArmed,
              recordSeconds: _recordSeconds,
              onTrailingTap: _onTrailingTap,
              onHoldStart: _onHoldStart,
              onHoldMove: _onHoldMove,
              onHoldEnd: _onHoldEnd,
              onHoldCancel: _onHoldCancel,
              onVoiceDelete: () => _stopVoice(send: false),
              onVoiceSend: () => _stopVoice(send: true),
              onFieldTap: () {
                if (_stickersOpen) setState(() => _stickersOpen = false);
              },
            ),
            if (_stickersOpen && !_recording)
              _StickerPickerSheet(
                chatId: widget.chatId,
                inline: true,
                onClose: () => setState(() => _stickersOpen = false),
              ),
          ],
      ),
    );
  }
}

class _AttachAction extends StatelessWidget {
  const _AttachAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: scheme.onSurface, size: 25),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isMine,
    required this.showSender,
    required this.time,
    required this.replyTo,
    required this.myId,
    required this.onLongPress,
    required this.onReply,
    required this.onReact,
    required this.onSenderTap,
    required this.onStickerTap,
    required this.onMediaTap,
  });

  final Message message;
  final bool isMine;
  final bool showSender;
  final String time;
  final Message? replyTo;
  final String? myId;
  final VoidCallback onLongPress;
  final VoidCallback onReply;
  final ValueChanged<String> onReact;
  final VoidCallback? onSenderTap;
  final VoidCallback onStickerTap;
  final VoidCallback onMediaTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m3 = FlashTheme.isMaterialYou(context);
    final onMine = FlashTheme.onMineFill(context);
    final hasFile = message.fileId != null;
    final showText = message.decryptionFailed || message.text.isNotEmpty;
    final isSticker = message.isSticker;
    final isVideoNote = message.isVideoNote;
    final reactions = message.reactions;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showSender && !isMine && message.senderUsername.isNotEmpty)
          GestureDetector(
            onTap: onSenderTap,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: StyledUserName(
                message.senderUsername,
                styleId: message.senderNameStyle,
                style: TextStyle(
                  color: scheme.secondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        if (replyTo != null) _ReplyPreview(replyTo: replyTo!, isMine: isMine),
        if (hasFile)
          if (message.isVoice)
            _VoiceMessage(
              fileId: message.fileId!,
              durationMs: message.duration,
              isMine: isMine,
            )
          else if (message.isVideoNote)
            _VideoNoteView(
              fileId: message.fileId!,
              durationMs: message.duration,
            )
          else
            _AttachmentView(
            fileId: message.fileId!,
            isSticker: isSticker,
            isMine: isMine,
            isVideo: message.isVideoAttachment,
            fileName: message.fileName,
            fileSize: message.fileSize,
            onStickerTap: onStickerTap,
            onMediaTap: onMediaTap,
          ),
        if (showText) ...[
          if (hasFile) const SizedBox(height: 5),
          Text(
            message.decryptionFailed
                ? tr('Не удалось расшифровать сообщение', 'Could not decrypt the message')
                : message.text,
            style: TextStyle(
              color: isMine ? onMine : scheme.onSurface,
              fontSize: 14.5,
              height: 1.35,
              fontStyle: message.decryptionFailed
                  ? FontStyle.italic
                  : FontStyle.normal,
            ),
          ),
        ],
        if (!hasFile && !showText)
          Text(
            tr('Стикер', 'Sticker'),
            style: TextStyle(
              color: isMine
                  ? onMine.withValues(alpha: 0.75)
                  : scheme.onSurfaceVariant,
              fontSize: 14,
              fontStyle: FontStyle.italic,
            ),
          ),
        if (!isSticker) ...[
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                time,
                style: TextStyle(
                  color: isMine
                      ? onMine.withValues(alpha: 0.7)
                      : scheme.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
              if (isMine) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.done_all_rounded,
                  size: 13,
                  color: onMine.withValues(alpha: 0.7),
                ),
              ],
            ],
          ),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: isMine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Align(
          alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: GestureDetector(
            onLongPress: onLongPress,
            onDoubleTap: onReply,
            child: isSticker || isVideoNote
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: content,
                  )
                : Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    padding: isVideoNote
                        ? EdgeInsets.zero
                        : const EdgeInsets.fromLTRB(12, 8, 12, 6),
                    decoration: BoxDecoration(
                      color: isMine
                          ? FlashTheme.mineFill(context)
                          : (m3
                                ? scheme.surfaceContainerHighest
                                : scheme.surfaceContainerHigh),
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(18),
                        topRight: const Radius.circular(18),
                        bottomLeft: Radius.circular(isMine ? 18 : 5),
                        bottomRight: Radius.circular(isMine ? 5 : 18),
                      ),
                      border: isMine
                          ? null
                          : Border.all(
                              color: scheme.outlineVariant.withValues(
                                alpha: m3 ? 0.18 : 0.3,
                              ),
                            ),
                    ),
                    child: content,
                  ),
          ),
        ),
        if (reactions.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(
              left: isMine ? 0 : 4,
              right: isMine ? 4 : 0,
              bottom: 2,
            ),
            child: Wrap(
              spacing: 4,
              children: reactions.map((reaction) {
                final mine = reaction.isMine(myId);
                return GestureDetector(
                  onTap: () => onReact(reaction.emoji),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: mine
                          ? scheme.primary.withValues(alpha: 0.22)
                          : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: mine
                            ? scheme.primary
                            : scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '${reaction.emoji} ${reaction.count}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: mine ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}

class _ReplyPreview extends StatelessWidget {
  const _ReplyPreview({required this.replyTo, required this.isMine});

  final Message replyTo;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onMine = FlashTheme.onMineFill(context);
    final text = replyTo.isSticker
        ? tr('Стикер', 'Sticker')
        : replyTo.text.trim().isEmpty
        ? (replyTo.fileId != null
              ? tr('Вложение', 'Attachment')
              : tr('Сообщение', 'Message'))
        : replyTo.text;
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      decoration: BoxDecoration(
        color: isMine
            ? Colors.black.withValues(alpha: 0.18)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: BorderSide(
            color: isMine ? onMine : scheme.primary,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            replyTo.senderUsername.isEmpty
                ? tr('Сообщение', 'Message')
                : replyTo.senderUsername,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: isMine ? onMine : scheme.primary,
            ),
          ),
          Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: isMine
                  ? onMine.withValues(alpha: 0.75)
                  : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _VoiceMessage extends ConsumerStatefulWidget {
  const _VoiceMessage({
    required this.fileId,
    required this.durationMs,
    required this.isMine,
  });

  final String fileId;
  final int durationMs;
  final bool isMine;

  @override
  ConsumerState<_VoiceMessage> createState() => _VoiceMessageState();
}

class _VoiceMessageState extends ConsumerState<_VoiceMessage> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _total = Duration.zero;
  late final List<StreamSubscription<dynamic>> _subs;

  @override
  void initState() {
    super.initState();
    _total = Duration(milliseconds: widget.durationMs);
    _subs = [
      _player.onPositionChanged.listen((value) {
        if (mounted) setState(() => _position = value);
      }),
      _player.onDurationChanged.listen((value) {
        if (mounted && value > Duration.zero) setState(() => _total = value);
      }),
      _player.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _playing = false;
            _position = Duration.zero;
          });
        }
      }),
    ];
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    try {
      final bytes = await ref.read(_fileBytesProvider(widget.fileId).future);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/voice_${widget.fileId}');
      if (!await file.exists() || (await file.length()) != bytes.length) {
        await file.writeAsBytes(bytes, flush: true);
      }
      await _player.play(DeviceFileSource(file.path));
      if (mounted) setState(() => _playing = true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось воспроизвести голосовое')),
      );
    }
  }

  String _format(Duration value) {
    final seconds = value.inSeconds;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final onMine = FlashTheme.onMineFill(context);
    final mineFill = FlashTheme.mineFill(context);
    final total = _total.inMilliseconds > 0
        ? _total.inMilliseconds
        : widget.durationMs;
    final progress = total <= 0
        ? 0.0
        : (_position.inMilliseconds / total).clamp(0.0, 1.0);
    final dim = widget.isMine ? onMine.withValues(alpha: 0.75) : scheme.onSurfaceVariant;
    return SizedBox(
      width: 220,
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: _toggle,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: widget.isMine ? onMine : accent,
                shape: BoxShape.circle,
              ),
              child: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: widget.isMine ? mineFill : scheme.onPrimary,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: dim.withValues(alpha: 0.3),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      widget.isMine ? onMine : accent,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_format(_position.inSeconds > 0 ? _position : _total)} · ${tr('голосовое', 'voice')}',
                  style: TextStyle(fontSize: 10.5, color: dim),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoNoteView extends ConsumerWidget {
  const _VideoNoteView({required this.fileId, required this.durationMs});

  final String fileId;
  final int durationMs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytesAsync = ref.watch(_fileBytesProvider(fileId));
    return bytesAsync.when(
      loading: () => Container(
        width: 220,
        height: 220,
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(60),
        ),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, _) => Container(
        width: 220,
        height: 220,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(60),
        ),
        child: const Text('Видео недоступно'),
      ),
      data: (bytes) =>
          _VideoNotePlayer(bytes: bytes, fileId: fileId, durationMs: durationMs),
    );
  }
}

class _VideoNotePlayer extends StatefulWidget {
  const _VideoNotePlayer({
    required this.bytes,
    required this.fileId,
    required this.durationMs,
  });

  final Uint8List bytes;
  final String fileId;
  final int durationMs;

  @override
  State<_VideoNotePlayer> createState() => _VideoNotePlayerState();
}

class _VideoNotePlayerState extends State<_VideoNotePlayer> {
  VideoPlayerController? _controller;
  bool _muted = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/note_${widget.fileId}.mp4');
      if (!await file.exists()) {
        await file.writeAsBytes(widget.bytes, flush: true);
      }
      final controller = VideoPlayerController.file(file);
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return GestureDetector(
      onTap: () {
        final active = _controller;
        if (active == null) return;
        setState(() => _muted = !_muted);
        active.setVolume(_muted ? 0 : 1);
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(60),
        child: SizedBox(
          width: 220,
          height: 220,
          child: controller == null
              ? Container(
                  color: Colors.black,
                  child: const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: controller.value.size.width,
                        height: controller.value.size.height,
                        child: VideoPlayer(controller),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      bottom: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _muted
                                  ? Icons.volume_off_rounded
                                  : Icons.volume_up_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                            if (widget.durationMs > 0) ...[
                              const SizedBox(width: 4),
                              Text(
                                '${widget.durationMs ~/ 60000}:${((widget.durationMs ~/ 1000) % 60).toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _AttachmentView extends ConsumerWidget {
  const _AttachmentView({
    required this.fileId,
    required this.isSticker,
    required this.isMine,
    required this.isVideo,
    required this.onStickerTap,
    required this.onMediaTap,
    this.fileName,
    this.fileSize,
  });

  final String fileId;
  final bool isSticker;
  final bool isMine;
  final bool isVideo;
  final String? fileName;
  final int? fileSize;
  final VoidCallback onStickerTap;
  final VoidCallback onMediaTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytesAsync = ref.watch(_fileBytesProvider(fileId));
    return bytesAsync.when(
      loading: () => SizedBox(
        width: 160,
        height: isSticker ? 120 : 64,
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 18,
            color: isMine
                ? FlashTheme.onMineFill(context).withValues(alpha: 0.7)
                : Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 6),
          Text(
            tr('Файл недоступен', 'File unavailable'),
            style: TextStyle(
              fontSize: 12,
              color: isMine
                  ? FlashTheme.onMineFill(context).withValues(alpha: 0.7)
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      data: (bytes) => _AttachmentContent(
        bytes: bytes,
        fileId: fileId,
        isSticker: isSticker,
        isMine: isMine,
        isVideo: isVideo,
        fileName: fileName,
        fileSize: fileSize,
        onStickerTap: onStickerTap,
        onMediaTap: onMediaTap,
      ),
    );
  }
}

class _AttachmentContent extends StatelessWidget {
  const _AttachmentContent({
    required this.bytes,
    required this.fileId,
    required this.isSticker,
    required this.isMine,
    required this.isVideo,
    required this.onStickerTap,
    required this.onMediaTap,
    this.fileName,
    this.fileSize,
  });

  final Uint8List bytes;
  final String fileId;
  final bool isSticker;
  final bool isMine;
  final bool isVideo;
  final String? fileName;
  final int? fileSize;
  final VoidCallback onStickerTap;
  final VoidCallback onMediaTap;

  Future<void> _open(BuildContext context) async {
    try {
      final dir = await getTemporaryDirectory();
      final ext = _extensionFor(bytes);
      final file = File('${dir.path}/flash_$fileId$ext');
      if (!await file.exists()) {
        await file.writeAsBytes(bytes, flush: true);
      }
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result.message)));
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Не удалось открыть: $error')));
    }
  }

  Future<void> _save(BuildContext context) async {
    try {
      if (_isImage(bytes)) {
        await Gal.putImageBytes(bytes, album: 'Flash', name: 'flash_$fileId');
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Картинка сохранена в галерею')),
        );
        return;
      }
      final ext = _extensionFor(bytes);
      final uri = await FilePicker.saveFile(
        fileName: 'flash_$fileId$ext',
        bytes: bytes,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(uri == null ? 'Сохранение отменено' : 'Файл сохранён'),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось сохранить: $error')));
    }
  }

  Future<void> _showOptions(BuildContext context) async {
    if (isSticker) {
      onStickerTap();
      return;
    }
    if (_isImage(bytes) || isVideo || _isVideo(bytes)) {
      onMediaTap();
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FlashColors.surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('Открыть'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _open(context);
              },
            ),
            ListTile(
              leading: Icon(
                _isImage(bytes)
                    ? Icons.download_for_offline_rounded
                    : Icons.save_alt_rounded,
              ),
              title: Text(
                _isImage(bytes) ? 'Скачать в галерею' : 'Скачать файл',
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _save(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onMine = FlashTheme.onMineFill(context);
    return SizedBox(
      width: isSticker ? 150 : 230,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(isSticker ? 0 : 10),
        child: GestureDetector(
          onTap: () => _showOptions(context),
          child: _isImage(bytes)
              ? ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isSticker ? 150 : 230,
                    maxHeight: isSticker ? 150 : 280,
                  ),
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                )
              : (isVideo || _isVideo(bytes))
              ? Container(
                  height: 156,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Stack(
                    children: [
                      const Center(
                        child: Icon(
                          Icons.play_circle_fill_rounded,
                          size: 52,
                          color: Colors.white,
                        ),
                      ),
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 8,
                        child: Text(
                          fileName == null
                              ? _labelFor(bytes, fallback: 'Видео')
                              : '$fileName'
                                    '${fileSize == null ? '' : ' · ${_formatSize(fileSize!)}'}',                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isMine
                        ? Colors.black.withValues(alpha: 0.16)
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _iconFor(bytes),
                        size: 28,
                        color: isMine ? onMine : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _labelFor(bytes),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isMine ? onMine : scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr('Нажмите, чтобы открыть', 'Tap to open'),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: isMine
                                    ? onMine.withValues(alpha: 0.75)
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  static bool _isImage(Uint8List bytes) {
    if (bytes.length < 12) return false;
    final isPng =
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final isJpg = bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
    final isGif =
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38;
    final isWebp =
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50;
    return isPng || isJpg || isGif || isWebp;
  }

  static bool _isVideo(Uint8List bytes) {
    if (bytes.length < 12) return false;
    final head = String.fromCharCodes(
      bytes.take(12),
    ).replaceAll('\u0000', ' ');
    if (head.contains('ftyp')) return true;
    if (bytes[0] == 0x1A && bytes[1] == 0x45 && bytes[2] == 0xDF) return true;
    return head.startsWith('RIFF') && head.contains('AVI');
  }

  static String _extensionFor(Uint8List bytes) {
    if (bytes.length < 12) return '.bin';
    if (_isImage(bytes)) {
      if (bytes[0] == 0x89) return '.png';
      if (bytes[1] == 0xD8) return '.jpg';
      if (bytes[0] == 0x47) return '.gif';
      return '.webp';
    }
    final head = String.fromCharCodes(bytes.take(12)).replaceAll('\u0000', ' ');
    if (head.startsWith('%PDF')) return '.pdf';
    if (head.startsWith('PK')) return '.zip';
    if (head.startsWith('OggS')) return '.ogg';
    if (head.startsWith('ID3')) return '.mp3';
    if (head.contains('ftyp')) return '.mp4';
    if (head.startsWith('RIFF') && head.contains('WAVE')) return '.wav';
    return '.bin';
  }

  static IconData _iconFor(Uint8List bytes) {
    final ext = _extensionFor(bytes);
    return switch (ext) {
      '.pdf' => Icons.picture_as_pdf_rounded,
      '.zip' => Icons.folder_zip_rounded,
      '.mp4' => Icons.videocam_rounded,
      '.mp3' || '.ogg' || '.wav' => Icons.audiotrack_rounded,
      _ => Icons.insert_drive_file_rounded,
    };
  }

  static String _labelFor(Uint8List bytes, {String? fallback}) {
    final ext = _extensionFor(bytes);
    if (ext == '.bin') return fallback ?? 'Файл';
    return 'Файл ${ext.substring(1).toUpperCase()}';
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes Б';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} КБ';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.sending,
    required this.hint,
    required this.canSend,
    required this.accent,
    required this.replyTo,
    required this.onCancelReply,
    required this.onSend,
    required this.onAttach,
    required this.onStickers,
    required this.stickersOpen,
    required this.voiceMode,
    required this.recording,
    required this.recordLocked,
    required this.recordCancelArmed,
    required this.recordSeconds,
    required this.onTrailingTap,
    required this.onHoldStart,
    required this.onHoldMove,
    required this.onHoldEnd,
    required this.onHoldCancel,
    required this.onVoiceDelete,
    required this.onVoiceSend,
    required this.onFieldTap,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool sending;
  final String hint;
  final bool canSend;
  final Color accent;
  final Message? replyTo;
  final VoidCallback onCancelReply;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final VoidCallback onStickers;
  final bool stickersOpen;
  final String voiceMode;
  final bool recording;
  final bool recordLocked;
  final bool recordCancelArmed;
  final int recordSeconds;
  final VoidCallback onTrailingTap;
  final GestureLongPressStartCallback onHoldStart;
  final GestureLongPressMoveUpdateCallback onHoldMove;
  final GestureLongPressEndCallback onHoldEnd;
  final VoidCallback onHoldCancel;
  final VoidCallback onVoiceDelete;
  final VoidCallback onVoiceSend;
  final VoidCallback onFieldTap;

  String get _clock {
    final s = recordSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m3 = FlashTheme.isMaterialYou(context);
    final accent = m3 ? scheme.primary : this.accent;
    final onAccent = m3 ? scheme.onPrimary : Colors.white;
    final fieldRadius = BorderRadius.circular(
      (FlashTheme.radiusOf(context) + 8).clamp(14, 28).toDouble(),
    );
    final idleButtonEnabled = enabled && !sending && !recording;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (replyTo != null && !recording)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 30,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            replyTo!.senderUsername.isEmpty
                                ? tr('Ответ', 'Reply')
                                : replyTo!.senderUsername,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                          Text(
                            replyTo!.isSticker
                                ? tr('Стикер', 'Sticker')
                                : replyTo!.text.trim().isEmpty
                                ? tr('Вложение', 'Attachment')
                                : replyTo!.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Отменить ответ', 'Cancel reply'),
                      onPressed: onCancelReply,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          if (recording)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                decoration: BoxDecoration(
                  color: recordCancelArmed
                      ? const Color(0x33FF4D4D)
                      : scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: recordCancelArmed
                        ? const Color(0x99FF4D4D)
                        : scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFF3B3B),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _clock,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        recordCancelArmed
                            ? tr('Отпустите — отменить', 'Release to cancel')
                            : recordLocked
                            ? tr('Идёт запись…', 'Recording…')
                            : tr(
                                'Влево — отмена · вверх — закрепить',
                                'Left to cancel · up to lock',
                              ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: recordCancelArmed
                              ? const Color(0xFFFF8A8A)
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (recordLocked) ...[
                      IconButton(
                        tooltip: tr('Удалить запись', 'Delete recording'),
                        onPressed: onVoiceDelete,
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                      IconButton.filled(
                        tooltip: tr('Отправить', 'Send'),
                        onPressed: onVoiceSend,
                        style: IconButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: onAccent,
                        ),
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ] else
                      const SizedBox(width: 8),
                  ],
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _RoundIconButton(
                    icon: Icons.add_rounded,
                    tooltip: tr('Прикрепить', 'Attach'),
                    enabled: idleButtonEnabled,
                    onTap: onAttach,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      onTap: onFieldTap,
                      enabled: enabled && !sending,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      style: const TextStyle(fontSize: 15),
                      decoration: InputDecoration(
                        hintText: hint,
                        filled: true,
                        fillColor: scheme.surfaceContainerHigh,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        suffixIcon: IconButton(
                          tooltip: stickersOpen
                              ? tr('Скрыть стикеры', 'Hide stickers')
                              : tr('Стикеры', 'Stickers'),
                          onPressed: enabled && !sending ? onStickers : null,
                          icon: Icon(
                            stickersOpen
                                ? Icons.keyboard_alt_outlined
                                : Icons.emoji_emotions_outlined,
                            size: 20,
                            color: stickersOpen
                                ? accent
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: fieldRadius,
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: fieldRadius,
                          borderSide: BorderSide(
                            color: scheme.outlineVariant.withValues(alpha: 0.4),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: fieldRadius,
                          borderSide: BorderSide(color: accent, width: 1.4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 46,
                    height: 46,
                    child: sending
                        ? DecoratedBox(
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(13),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: onAccent,
                              ),
                            ),
                          )
                        : canSend
                        ? IconButton.filled(
                            tooltip: tr('Отправить', 'Send'),
                            onPressed: enabled ? onSend : null,
                            style: IconButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: onAccent,
                              disabledBackgroundColor:
                                  scheme.surfaceContainerHighest,
                              disabledForegroundColor:
                                  scheme.onSurfaceVariant.withValues(alpha: 0.5),
                              shape: const CircleBorder(),
                            ),
                            icon: const Icon(Icons.arrow_upward_rounded),
                          )
                        : GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: idleButtonEnabled ? onTrailingTap : null,
                            onLongPressStart:
                                idleButtonEnabled ? onHoldStart : null,
                            onLongPressMoveUpdate:
                                idleButtonEnabled ? onHoldMove : null,
                            onLongPressEnd:
                                idleButtonEnabled ? onHoldEnd : null,
                            onLongPressCancel:
                                idleButtonEnabled ? onHoldCancel : null,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              decoration: BoxDecoration(
                                color: idleButtonEnabled
                                    ? accent
                                    : scheme.surfaceContainerHighest,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                voiceMode == 'video'
                                    ? Icons.videocam_rounded
                                    : Icons.mic_rounded,
                                color: idleButtonEnabled
                                    ? onAccent
                                    : scheme.onSurfaceVariant.withValues(
                                        alpha: 0.5,
                                      ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 46,
      height: 46,
      child: IconButton(
        tooltip: tooltip,
        onPressed: enabled ? onTap : null,
        style: IconButton.styleFrom(
          backgroundColor: scheme.surfaceContainerHigh,
          foregroundColor: scheme.onSurfaceVariant,
          disabledBackgroundColor: scheme.surfaceContainerHigh.withValues(
            alpha: 0.5,
          ),
          disabledForegroundColor: scheme.onSurfaceVariant.withValues(
            alpha: 0.4,
          ),
          shape: const CircleBorder(),
        ),
        icon: Icon(icon),
      ),
    );
  }
}


class _StickerPickerSheet extends ConsumerStatefulWidget {
  const _StickerPickerSheet({
    required this.chatId,
    this.inline = false,
    this.onClose,
  });

  final String chatId;
  final bool inline;
  final VoidCallback? onClose;

  @override
  ConsumerState<_StickerPickerSheet> createState() =>
      _StickerPickerSheetState();
}

class _StickerPickerSheetState extends ConsumerState<_StickerPickerSheet> {
  late Future<List<StickerPack>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<StickerPack>> _load() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return const [];
    return api.fetchStickerPacks();
  }

  void _send(String fileId) {
    if (!widget.inline) Navigator.of(context).pop();
    ref.read(chatMessagesProvider(widget.chatId).notifier).sendSticker(fileId);
  }

  Future<void> _manage() async {
    final router = GoRouter.of(context);
    if (widget.inline) {
      widget.onClose?.call();
    } else {
      Navigator.of(context).pop();
    }
    await router.push('/stickers');
    if (!mounted) return;
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxHeight = widget.inline
        ? (MediaQuery.sizeOf(context).height * 0.34).clamp(220.0, 340.0)
        : MediaQuery.sizeOf(context).height * 0.62;
    final panel = SizedBox(
      height: maxHeight,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(widget.inline ? 16 : 20, 0, 6, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Стикеры', 'Stickers'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _manage,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('Мои паки', 'My packs')),
                ),
                if (widget.inline)
                  IconButton(
                    tooltip: tr('Закрыть', 'Close'),
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<StickerPack>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        tr(
                          'Не удалось загрузить стикеры\n${snapshot.error}',
                          'Could not load stickers\n${snapshot.error}',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  );
                }
                final packs = snapshot.data ?? const <StickerPack>[];
                if (packs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            tr(
                              'У вас пока нет стикер-паков.\n'
                                  'Создайте свой пак или добавьте чужой, '
                                  'открыв стикер в чате.',
                              'You have no sticker packs yet.\n'
                                  'Create your own pack or add someone '
                                  "else's by opening a sticker in a chat.",
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _manage,
                            icon: const Icon(Icons.add_rounded),
                            label: Text(tr('Создать пак', 'Create pack')),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    for (final pack in packs) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                        child: Text(
                          pack.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (pack.stickers.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, left: 4),
                          child: Text(
                            tr('Пак пока пуст', 'Pack is empty'),
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final sticker in pack.stickers)
                              _StickerThumb(
                                fileId: sticker.fileId,
                                onTap: () => _send(sticker.fileId),
                              ),
                          ],
                        ),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
    if (!widget.inline) return panel;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.25),
          ),
        ),
      ),
      child: panel,
    );
  }
}

class _StickerPackSheet extends ConsumerStatefulWidget {
  const _StickerPackSheet({required this.fileId, required this.chatId});

  final String fileId;
  final String chatId;

  @override
  ConsumerState<_StickerPackSheet> createState() => _StickerPackSheetState();
}

class _StickerPackSheetState extends ConsumerState<_StickerPackSheet> {
  StickerPack? _pack;
  bool _loading = true;
  bool _subscribing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = ref.read(apiClientProvider);
    try {
      StickerPack? pack;
      try {
        pack = await api?.fetchStickerPackByFile(widget.fileId);
      } catch (_) {
        // Если сервер не отдал пак по file_id, ищем его в общем списке.
        final packs = await api?.fetchStickerPacks() ?? const <StickerPack>[];
        pack = packs.firstWhereOrNull(
          (item) => item.stickers.any(
            (sticker) => sticker.fileId == widget.fileId,
          ),
        );
      }
      if (pack == null) throw StateError('Стикер-пак не найден');
      if (!mounted) return;
      setState(() {
        _pack = pack;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _subscribe() async {
    final pack = _pack;
    final api = ref.read(apiClientProvider);
    if (pack == null || api == null || _subscribing) return;
    setState(() => _subscribing = true);
    try {
      await api.subscribeStickerPack(pack.id);
      if (!mounted) return;
      setState(() {
        _pack = StickerPack(
          id: pack.id,
          name: pack.name,
          creatorId: pack.creatorId,
          isMine: pack.isMine,
          isSubscribed: true,
          stickers: pack.stickers,
        );
        _subscribing = false;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Стикер-пак добавлен')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _subscribing = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  void _send(String fileId) {
    Navigator.of(context).pop();
    ref.read(chatMessagesProvider(widget.chatId).notifier).sendSticker(fileId);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.62;
    return SizedBox(
      height: maxHeight,
      child: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text(
                    'Загружаем стикер-пак…',
                    style: TextStyle(color: FlashColors.textSecondary),
                  ),
                ],
              ),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: FlashColors.textSecondary),
                ),
              ),
            )
          : _buildPack(context, _pack!),
    );
  }

  Widget _buildPack(BuildContext context, StickerPack pack) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pack.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${pack.stickers.length} стикеров',
                      style: const TextStyle(
                        fontSize: 12,
                        color: FlashColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!pack.isSubscribed)
                FilledButton.tonalIcon(
                  onPressed: _subscribing ? null : _subscribe,
                  icon: _subscribing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Добавить себе'),
                )
              else if (pack.isMine)
                TextButton(
                  onPressed: () {
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    router.push('/stickers');
                  },
                  child: const Text('Управление'),
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: FlashColors.green,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Добавлен',
                        style: TextStyle(
                          fontSize: 12,
                          color: FlashColors.green,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: pack.stickers.isEmpty
              ? const Center(
                  child: Text(
                    'В этом паке пока нет стикеров',
                    style: TextStyle(color: FlashColors.textSecondary),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                      ),
                  itemCount: pack.stickers.length,
                  itemBuilder: (context, index) {
                    final sticker = pack.stickers[index];
                    return _StickerThumb(
                      fileId: sticker.fileId,
                      onTap: () => _send(sticker.fileId),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _StickerThumb extends ConsumerWidget {
  const _StickerThumb({required this.fileId, required this.onTap});

  final String fileId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytesAsync = ref.watch(_fileBytesProvider(fileId));
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          color: FlashColors.surfaceHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(6),
        child: bytesAsync.when(
          loading: () => const Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (_, _) => const Icon(
            Icons.broken_image_outlined,
            color: FlashColors.textMuted,
          ),
          data: (bytes) => Image.memory(bytes, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline_rounded,
              size: 42,
              color: FlashColors.textMuted,
            ),
            SizedBox(height: 12),
            Text(
              'Пока нет сообщений',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            SizedBox(height: 6),
            Text(
              'Напишите первым',
              style: TextStyle(color: FlashColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 36,
              color: FlashColors.red,
            ),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: const Text('Повторить')),
          ],
        ),
      ),
    );
  }
}
