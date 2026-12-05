import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/chat.dart';
import '../state/app_controller.dart';
import '../state/chats_controller.dart';
import '../state/presence.dart';
import '../widgets/user_avatar.dart';

/// Заглушка экрана чата для первого этапа: список и realtime уже работают,
/// сообщения появятся на следующем шаге.
class ChatStubScreen extends ConsumerStatefulWidget {
  const ChatStubScreen({super.key, required this.chatId, this.chat});

  final String chatId;
  final Chat? chat;

  @override
  ConsumerState<ChatStubScreen> createState() => _ChatStubScreenState();
}

class _ChatStubScreenState extends ConsumerState<ChatStubScreen> {
  Chat? get _resolvedChat {
    if (widget.chat != null) return widget.chat;
    final chats = ref.watch(chatsControllerProvider).value;
    return chats?.firstWhereOrNull((chat) => chat.id == widget.chatId);
  }

  @override
  void initState() {
    super.initState();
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
  Widget build(BuildContext context) {
    final chat = _resolvedChat;
    final profile = ref.watch(appControllerProvider).value?.activeProfile;
    final presence = ref.watch(presenceProvider);
    final online =
        chat != null &&
        chat.isDirect &&
        chat.otherUser != null &&
        presence.contains(chat.otherUser!.id);
    final avatarUrl = profile?.resolveFileUrl(chat?.displayAvatarUrl);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Назад',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: chat == null
            ? const Text('Чат')
            : Row(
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
                        Text(
                          chat.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          chat.isDirect
                              ? (online ? 'в сети' : 'не в сети')
                              : chat.typeLabel,
                          style: TextStyle(
                            color: online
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
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: FlashColors.surfaceHigh,
                  shape: BoxShape.circle,
                  border: Border.all(color: FlashColors.border),
                ),
                child: const Icon(
                  Icons.forum_outlined,
                  size: 34,
                  color: FlashColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Сообщения — следующий шаг',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Список чатов, вход и realtime уже готовы.\n'
                'Экран переписки и отправка сообщений появятся дальше.',
                textAlign: TextAlign.center,
                style: TextStyle(color: FlashColors.textSecondary, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
