import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/user_name_style.dart';
import '../models/chat.dart';
import '../models/user.dart';
import '../state/app_controller.dart';
import '../state/appearance_controller.dart';
import '../state/call_controller.dart';
import '../state/presence.dart';
import '../state/chats_controller.dart';
import '../widgets/user_avatar.dart';

class UserProfileScreen extends ConsumerStatefulWidget {
  const UserProfileScreen({super.key, required this.username});

  final String username;

  @override
  ConsumerState<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends ConsumerState<UserProfileScreen> {
  AppUser? _user;
  bool _loading = true;
  bool _startingChat = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = ref.read(apiClientProvider);
    try {
      final user = await api?.fetchUser(widget.username);
      if (!mounted) return;
      setState(() {
        _user = user;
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

  Future<void> _openChat() async {
    final user = _user;
    final api = ref.read(apiClientProvider);
    if (user == null || api == null || _startingChat) return;
    setState(() => _startingChat = true);
    try {
      final chatId = await api.createDirectChat(user.id);
      if (!mounted) return;
      await ref.read(chatsControllerProvider.notifier).refresh();
      if (!mounted) return;
      context.push('/chats/$chatId');
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _startingChat = false);
    }
  }

  Future<void> _startCall(bool video) async {
    final user = _user;
    final api = ref.read(apiClientProvider);
    if (user == null || api == null) return;
    try {
      final chatId = await api.createDirectChat(user.id);
      if (!mounted) return;
      ref
          .read(callControllerProvider.notifier)
          .startCall(
            Chat(
              id: chatId,
              type: 'direct',
              createdAt: 0,
              lastReadAt: 0,
              isPinned: false,
              isBlocked: false,
              role: 'member',
              isMuted: false,
              unread: 0,
              otherUser: ChatUser(
                id: user.id,
                username: user.username,
                displayName: user.label,
                lastSeen: user.lastSeen,
                avatarUrl: user.avatarUrl,
              ),
            ),
            video: video,
          );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider).value;
    final profile = app?.activeProfile;
    final me = app?.user;
    final presence = ref.watch(presenceProvider);
    final user = _user;
    final isMe = user != null && me != null && user.id == me.id;
    final online = user != null && presence.contains(user.id);
    final avatarUrl = profile?.resolveFileUrl(user?.avatarUrl);
    final appearance =
        ref.watch(appearanceProvider).value ?? const AppearanceState();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: tr('Назад', 'Back'),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/chats');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Профиль'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.person_off_rounded,
                      size: 42,
                      color: FlashColors.textMuted,
                    ),
                    const SizedBox(height: 12),
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                const SizedBox(height: 12),
                Center(
                  child: UserAvatar(
                    name: user?.label ?? widget.username,
                    imageUrl: avatarUrl,
                    size: 112,
                    showOnline: true,
                    online: online,
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: StyledUserName(
                          user?.label ?? widget.username,
                          styleId: user?.nameStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (user?.badge != null && user!.badge!.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            user.badge!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: Text(
                    '@${user?.username ?? widget.username}',
                    style: const TextStyle(
                      color: FlashColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (user != null) ...[
                  const SizedBox(height: 4),
                  Center(
                    child: Text(
                      isMe
                          ? tr('Это вы', 'This is you')
                          : online
                          ? appearance.onlineText('в сети', 'online')
                          : appearance.awayText('не в сети', 'offline'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: online
                            ? FlashColors.green
                            : FlashColors.textSecondary,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                if (isMe)
                  FilledButton.icon(
                    onPressed: () => context.push('/settings/profile'),
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('Редактировать профиль'),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _startingChat ? null : _openChat,
                          icon: _startingChat
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.chat_bubble_rounded),
                          label: const Text('Написать'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _ProfileCallButton(
                        icon: Icons.call_rounded,
                        tooltip: 'Аудиозвонок',
                        onPressed: () => _startCall(false),
                      ),
                      const SizedBox(width: 10),
                      _ProfileCallButton(
                        icon: Icons.videocam_rounded,
                        tooltip: 'Видеозвонок',
                        onPressed: () => _startCall(true),
                      ),
                    ],
                  ),
                const SizedBox(height: 22),
                _InfoCard(
                  title: 'О себе',
                  value: user?.bio.trim().isNotEmpty == true
                      ? user!.bio
                      : 'Пользователь пока ничего не рассказал о себе.',
                ),
                const SizedBox(height: 12),
                _InfoCard(
                  title: 'Username',
                  value: '@${user?.username ?? widget.username}',
                ),
              ],
            ),
    );
  }
}

class _ProfileCallButton extends StatelessWidget {
  const _ProfileCallButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: FlashColors.surfaceHigh,
        shape: const CircleBorder(
          side: BorderSide(color: FlashColors.borderStrong),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 21),
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FlashColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: FlashColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: FlashColors.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 14.5, height: 1.4)),
        ],
      ),
    );
  }
}
