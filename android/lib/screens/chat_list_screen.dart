import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shimmer/shimmer.dart';

import '../core/errors.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/user_name_style.dart';
import '../models/chat.dart';
import '../state/app_controller.dart';
import '../state/appearance_controller.dart';
import '../state/chats_controller.dart';
import '../state/presence.dart';
import '../widgets/connection_badge.dart';
import '../widgets/user_avatar.dart';

class ChatListScreen extends ConsumerWidget {
  const ChatListScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider).value;
    final profile = app?.activeProfile;
    final user = app?.user;
    final chatsAsync = ref.watch(chatsControllerProvider);
    final status = ref.watch(realtimeStatusProvider);
    ref.watch(appearanceProvider.select((value) => value.value?.language ?? 'ru'));
    final scheme = Theme.of(context).colorScheme;

    final content = SafeArea(
      bottom: !embedded,
      child: Column(
        children: [
          _Header(
            name: user?.label ?? profile?.displayName ?? 'Flash',
            username: user?.username,
            avatarUrl: profile?.resolveFileUrl(user?.avatarUrl),
            status: status,
            embedded: embedded,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: RefreshIndicator(
              color: scheme.primary,
              backgroundColor: scheme.surfaceContainerHigh,
              onRefresh: () => _refresh(context, ref),
              child: _buildBody(context, ref, chatsAsync),
            ),
          ),
        ],
      ),
    );

    if (embedded) return content;
    return Scaffold(body: content);
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Chat>> chatsAsync,
  ) {
    if (chatsAsync.isLoading && !chatsAsync.hasValue) {
      return const _ChatsSkeleton();
    }

    if (chatsAsync.hasError && !chatsAsync.hasValue) {
      final error = chatsAsync.error;
      final message = error is ApiException ? error.message : '$error';
      return _ScrollableCenter(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 46,
              color: FlashColors.textMuted,
            ),
            const SizedBox(height: 16),
            Text(
              tr('Не удалось загрузить чаты', 'Could not load chats'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: FlashColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () => ref.invalidate(chatsControllerProvider),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(tr('Повторить', 'Retry')),
            ),
          ],
        ),
      );
    }

    final chats = chatsAsync.value ?? const <Chat>[];
    if (chats.isEmpty) {
      return _ScrollableCenter(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: FlashColors.surfaceHigh,
                shape: BoxShape.circle,
                border: Border.all(color: FlashColors.border),
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 38,
                color: FlashColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              tr('Пока нет чатов', 'No chats yet'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Когда появится первый диалог,\nон отобразится здесь.',
                'Your first conversation\nwill appear here.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: FlashColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 18),
            TextButton.icon(
              onPressed: () => _refresh(context, ref),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(tr('Обновить', 'Refresh')),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(14, 8, 14, embedded ? 108 : 18),
      itemCount: chats.length,
      itemBuilder: (context, index) {
        final chat = chats[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _ChatTile(chat: chat),
        );
      },
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(chatsControllerProvider.notifier).refresh();
    } catch (error) {
      if (!context.mounted) return;
      final message = error is ApiException
          ? error.message
          : 'Не удалось обновить чаты';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.username,
    required this.avatarUrl,
    required this.status,
    required this.embedded,
  });

  final String name;
  final String? username;
  final String? avatarUrl;
  final RealtimeStatus status;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 10),
      child: Row(
        children: [
          UserAvatar(name: name, imageUrl: avatarUrl, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onLongPress: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(tr('⚡ Пасхалка: ты быстрее молнии!', '⚡ Easter egg: you are faster than lightning!')),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      child: const Text(
                        'Flash',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConnectionBadge(status: status, compact: true),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  username == null ? tr('Мессенджер', 'Messenger') : '@$username',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: FlashColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Поиск', 'Search'),
            onPressed: () => context.push('/search'),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: tr('Создать группу или канал', 'Create group or channel'),
            onPressed: () => context.push('/chats/create'),
            icon: const Icon(Icons.add_rounded),
          ),
          if (!embedded)
            IconButton(
              tooltip: tr('Настройки', 'Settings'),
              onPressed: () => context.go('/settings'),
              icon: const Icon(Icons.settings_outlined),
            ),
        ],
      ),
    );
  }
}

class _ChatTile extends ConsumerWidget {
  const _ChatTile({required this.chat});

  final Chat chat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(appControllerProvider).value?.activeProfile;
    final presence = ref.watch(presenceProvider);
    final otherId = chat.otherUser?.id;
    final online =
        chat.isDirect && otherId != null && presence.contains(otherId);
    final avatarUrl = profile?.resolveFileUrl(chat.displayAvatarUrl);
    final appearance =
        ref.watch(appearanceProvider).value ?? const AppearanceState();
    final subtitle = chat.isDirect
        ? (online
              ? appearance.onlineText('в сети', 'online')
              : appearance.awayText('не в сети', 'offline'))
        : chat.isSaved
        ? tr('Сохранённые сообщения', 'Saved messages')
        : (chat.type == 'channel' ? tr('Канал', 'Channel') : tr('Группа', 'Group'));
    final hasUnread = chat.unread > 0;
    final scheme = Theme.of(context).colorScheme;
    final tileRadius = BorderRadius.circular(FlashTheme.radiusOf(context) + 4);

    return Material(
      color: scheme.surfaceContainer,
      borderRadius: tileRadius,
      child: InkWell(
        borderRadius: tileRadius,
        onTap: () => context.push('/chats/${chat.id}', extra: chat),
        onLongPress: () => _showActions(context, ref),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: tileRadius,
            border: Border.all(
              color: hasUnread
                  ? scheme.primary.withValues(alpha: 0.45)
                  : scheme.outlineVariant.withValues(alpha: 0.22),
            ),
          ),
          child: Row(
            children: [
              UserAvatar(
                name: chat.title,
                imageUrl: avatarUrl,
                size: 54,
                showOnline: chat.isDirect && chat.otherUser != null,
                online: online,
                borderColor: scheme.surfaceContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: StyledUserName(
                            chat.title,
                            styleId: chat.isDirect
                                ? chat.otherUser?.nameStyle
                                : null,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: hasUnread
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (chat.otherUser?.badge != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: FlashTheme.selectedFill(context),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              chat.otherUser!.badge!,
                              style: TextStyle(
                                color: FlashTheme.onSelectedFill(context),
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        if (chat.isPinned) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.push_pin_rounded,
                            size: 13,
                            color: FlashColors.textMuted,
                          ),
                        ],
                        if (chat.isMuted) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.volume_off_rounded,
                            size: 13,
                            color: FlashColors.textMuted,
                          ),
                        ],
                        if (chat.isBlocked) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.block_rounded,
                            size: 13,
                            color: FlashColors.red,
                          ),
                        ],
                        const Spacer(),
                        if (hasUnread)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: FlashTheme.selectedFill(context),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              chat.unread > 99 ? '99+' : '${chat.unread}',
                              style: TextStyle(
                                color: FlashTheme.onSelectedFill(context),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: online
                                  ? FlashColors.green
                                  : scheme.onSurfaceVariant,
                              fontSize: 12.5,
                              fontWeight: online
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (!chat.isSaved &&
                            chat.type != 'direct' &&
                            chat.role == 'admin')
                          Text(
                            tr('админ', 'admin'),
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showActions(BuildContext context, WidgetRef ref) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    chat.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: Icon(
              chat.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
            ),
            title: Text(chat.isPinned ? 'Открепить' : 'Закрепить'),
            onTap: () => Navigator.of(sheetContext).pop('pin'),
          ),
          if (chat.unread > 0)
            ListTile(
              leading: const Icon(Icons.done_all_rounded),
              title: const Text('Отметить прочитанным'),
              onTap: () => Navigator.of(sheetContext).pop('read'),
            ),
          ListTile(
            leading: Icon(
              chat.isBlocked ? Icons.lock_open_rounded : Icons.block_rounded,
              color: chat.isBlocked ? null : FlashColors.red,
            ),
            title: Text(chat.isBlocked ? 'Разблокировать' : 'Заблокировать'),
            onTap: () => Navigator.of(sheetContext).pop('block'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );

    if (action == null) return;
    try {
      final controller = ref.read(chatsControllerProvider.notifier);
      switch (action) {
        case 'pin':
          await controller.togglePinned(chat);
        case 'read':
          await controller.markRead(chat);
        case 'block':
          await controller.toggleBlocked(chat);
      }
    } catch (error) {
      if (!context.mounted) return;
      final message = error is ApiException ? error.message : 'Ошибка';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

class _ScrollableCenter extends StatelessWidget {
  const _ScrollableCenter({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(padding: const EdgeInsets.all(28), child: child),
            ),
          ),
        );
      },
    );
  }
}

class _ChatsSkeleton extends StatelessWidget {
  const _ChatsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: FlashColors.surfaceHigh,
      highlightColor: FlashColors.surfaceHigher,
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
        itemCount: 8,
        itemBuilder: (context, index) => Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: FlashColors.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  color: FlashColors.surfaceHigher,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 130,
                      height: 12,
                      decoration: BoxDecoration(
                        color: FlashColors.surfaceHigher,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: 80,
                      height: 9,
                      decoration: BoxDecoration(
                        color: FlashColors.surfaceHigher,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
