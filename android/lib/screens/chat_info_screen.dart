import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/errors.dart';
import '../core/theme.dart';
import '../models/chat.dart';
import '../models/chat_info.dart';
import '../state/app_controller.dart';
import '../state/chats_controller.dart';
import '../widgets/user_avatar.dart';

class ChatInfoScreen extends ConsumerStatefulWidget {
  const ChatInfoScreen({super.key, required this.chatId, this.chat});

  final String chatId;
  final Chat? chat;

  @override
  ConsumerState<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends ConsumerState<ChatInfoScreen> {
  ChatInfo? _info;
  bool _loading = true;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await api.fetchChatInfo(widget.chatId);
      if (!mounted) return;
      setState(() => _info = info);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error is ApiException ? error.message : '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? get _avatarUrl {
    final profile = ref.read(appControllerProvider).value?.activeProfile;
    return profile?.resolveFileUrl(_info?.avatarUrl);
  }

  Future<void> _run(Future<void> Function() action, String? success) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() => _busy = true);
    try {
      await action();
      await ref.read(chatsControllerProvider.notifier).refresh();
      await _load();
      if (!mounted) return;
      if (success != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(success)));
      }
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiException ? error.message : 'Ошибка';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editInfo() async {
    final info = _info;
    if (info == null) return;
    final nameController = TextEditingController(text: info.name);
    final bioController = TextEditingController(text: info.bio);
    final usernameController = TextEditingController(text: info.username);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Изменить информацию'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Название'),
              ),
              TextField(
                controller: bioController,
                maxLength: 130,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Описание'),
              ),
              TextField(
                controller: usernameController,
                maxLength: 32,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Публичный username',
                  helperText: 'Оставьте пустым для приватного чата',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    await _run(
      () => api.updateChatInfo(
        widget.chatId,
        name: nameController.text.trim(),
        bio: bioController.text.trim(),
        username: usernameController.text.trim().toLowerCase(),
      ),
      'Информация обновлена',
    );
  }

  Future<void> _manageMember(ChatMember member, String action) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    switch (action) {
      case 'promote':
        await _run(
          () => api.manageMember(widget.chatId, member.id, 'promote',
              promote: !member.isAdmin),
          member.isAdmin
              ? 'Права администратора сняты'
              : 'Назначен администратором',
        );
      case 'mute':
        await _run(
          () => api.manageMember(widget.chatId, member.id, 'mute',
              mute: !member.isMuted),
          member.isMuted ? 'Пользователь размучен' : 'Пользователь заглушён',
        );
      case 'kick':
        final confirm = await _confirm(
          'Исключить ${member.label}?',
          'Пользователь будет удалён из чата.',
        );
        if (confirm != true) return;
        await _run(
          () => api.manageMember(widget.chatId, member.id, 'kick'),
          'Участник исключён',
        );
    }
  }

  Future<bool?> _confirm(String title, String message) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: FlashColors.red),
            child: const Text('Подтвердить'),
          ),
        ],
      ),
    );
  }

  Future<void> _regenerateInvite() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() => _busy = true);
    try {
      final code = await api.regenerateInvite(widget.chatId);
      await _load();
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: code));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Новая ссылка скопирована: $code')),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiException ? error.message : 'Ошибка';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final confirm = await _confirm(
      'Выйти из чата?',
      'Вы больше не будете получать сообщения из этого чата.',
    );
    if (confirm != true) return;
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    await _run(
      () => api.leaveChat(widget.chatId),
      'Вы вышли из чата',
    );
    if (mounted) context.pop();
  }

  Future<void> _delete() async {
    final confirm = await _confirm(
      'Удалить чат?',
      'Чат и все сообщения будут удалены для всех участников. Это действие необратимо.',
    );
    if (confirm != true) return;
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() => _busy = true);
    try {
      await api.deleteChat(widget.chatId);
      await ref.read(chatsControllerProvider.notifier).refresh();
      if (!mounted) return;
      context.pop();
      context.pop();
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiException ? error.message : 'Ошибка';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = ref.watch(
      appControllerProvider.select((value) => value.value?.user?.id),
    );
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Назад',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(_info?.isChannel == true ? 'О канале' : 'О группе'),
        actions: [
          if (_info?.isAdmin == true && !_busy)
            IconButton(
              tooltip: 'Изменить',
              onPressed: _editInfo,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: _buildBody(myId),
    );
  }

  Widget _buildBody(String? myId) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _load,
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }
    final info = _info;
    if (info == null) return const SizedBox.shrink();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Center(
            child: UserAvatar(
              name: info.name.isEmpty ? 'Чат' : info.name,
              imageUrl: _avatarUrl,
              size: 96,
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              info.name.isEmpty
                  ? (info.isChannel ? 'Канал' : 'Группа')
                  : info.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
          if (info.username.isNotEmpty) ...[
            const SizedBox(height: 4),
            Center(
              child: Text(
                '@${info.username}',
                style: const TextStyle(
                  color: FlashColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
          ],
          if (info.bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              info.bio,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: FlashColors.textSecondary,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Center(
            child: Text(
              '${info.members.length} '
              '${_plural(info.members.length, 'участник', 'участника', 'участников')}',
              style: const TextStyle(
                color: FlashColors.textMuted,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (info.isAdmin) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: FlashColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: FlashColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Приглашение',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Поделитесь кодом — по нему можно вступить в чат.',
                    style: TextStyle(
                      color: FlashColors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SelectableText(
                    info.inviteCode.isEmpty ? '—' : info.inviteCode,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (info.inviteCode.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: info.inviteCode),
                                  );
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Код скопирован'),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Копировать'),
                        ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: _busy ? null : _regenerateInvite,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Обновить'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
          const Text(
            'Участники',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 6),
          ...info.members.map(
            (member) => _MemberTile(
              member: member,
              isMe: member.id == myId,
              isOwner: member.id == info.createdBy,
              canManage:
                  info.isAdmin && member.id != myId && member.id != info.createdBy,
              onManage: (action) => _manageMember(member, action),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _busy ? null : _leave,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Выйти из чата'),
          ),
          if (info.createdBy == myId) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _delete,
              style: OutlinedButton.styleFrom(
                foregroundColor: FlashColors.red,
                side: const BorderSide(color: FlashColors.red),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Удалить чат'),
            ),
          ],
        ],
      ),
    );
  }

  String _plural(int count, String one, String few, String many) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return one;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) return few;
    return many;
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.member,
    required this.isMe,
    required this.isOwner,
    required this.canManage,
    required this.onManage,
  });

  final ChatMember member;
  final bool isMe;
  final bool isOwner;
  final bool canManage;
  final ValueChanged<String> onManage;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: UserAvatar(
        name: member.label,
        imageUrl: null,
        size: 42,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              isMe ? '${member.label} (вы)' : member.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isOwner) ...[
            const SizedBox(width: 6),
            _Chip(text: 'владелец', color: FlashColors.yellow),
          ] else if (member.isAdmin) ...[
            const SizedBox(width: 6),
            _Chip(text: 'админ', color: Theme.of(context).colorScheme.primary),
          ],
          if (member.isMuted) ...[
            const SizedBox(width: 4),
            const Icon(
              Icons.volume_off_rounded,
              size: 14,
              color: FlashColors.textMuted,
            ),
          ],
        ],
      ),
      subtitle: Text(
        '@${member.username}',
        style: const TextStyle(fontSize: 12),
      ),
      trailing: canManage
          ? PopupMenuButton<String>(
              onSelected: onManage,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'promote',
                  child: Text(
                    member.isAdmin ? 'Снять админа' : 'Сделать админом',
                  ),
                ),
                PopupMenuItem(
                  value: 'mute',
                  child: Text(
                    member.isMuted ? 'Размутить' : 'Заглушить',
                  ),
                ),
                const PopupMenuItem(
                  value: 'kick',
                  child: Text('Исключить'),
                ),
              ],
            )
          : null,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
