import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/custom_status.dart';
import '../core/user_name_style.dart';
import '../state/app_controller.dart';
import '../state/appearance_controller.dart';
import '../state/presence.dart';
import '../widgets/connection_badge.dart';
import '../widgets/user_avatar.dart';
import 'privacy_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider).value;
    final profile = app?.activeProfile;
    final user = app?.user;
    final status = ref.watch(realtimeStatusProvider);
    final appearance =
        ref.watch(appearanceProvider).value ?? const AppearanceState();
    final avatarUrl = profile?.resolveFileUrl(user?.avatarUrl);

    return Scaffold(
      appBar: embedded
          ? null
          : AppBar(
              leading: IconButton(
                tooltip: 'Назад',
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/chats');
                  }
                },
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              title: const Text('Настройки'),
            ),
      body: SafeArea(
        bottom: !embedded,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            embedded ? 18 : 8,
            16,
            embedded ? 110 : 24,
          ),
          children: [
            if (embedded) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 16),
                child: Text(
                  'Настройки',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ],
            _Card(
              padding: EdgeInsets.zero,
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: user == null
                    ? null
                    : () => context.push('/settings/profile'),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      UserAvatar(
                        name: user?.label ?? 'Гость',
                        imageUrl: avatarUrl,
                        size: 64,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: StyledUserName(
                                    user?.label ?? 'Не выполнен вход',
                                    styleId: user?.nameStyle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (user?.badge != null) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      user!.badge!,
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
                            if (user != null) ...[
                              const SizedBox(height: 4),
                              FutureBuilder<String>(
                                future: CustomStatus.load(),
                                builder: (context, snapshot) {
                                  final status = snapshot.data ?? '';
                                  return Text(
                                    status.isNotEmpty ? status : '@${user.username}',
                                    style: const TextStyle(
                                      color: FlashColors.textSecondary,
                                      fontSize: 13,
                                    ),
                                  );
                                },
                              ),
                            ],
                            if (user?.bio.isNotEmpty == true) ...[
                              const SizedBox(height: 8),
                              Text(
                                user!.bio,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: FlashColors.textSecondary,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: FlashColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const _SectionLabel('Оформление'),
            _Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.palette_outlined),
                    title: const Text('Цвет, обои и текст'),
                    subtitle: Text(
                      '${_accentName(appearance)} · '
                      '${appearance.hasCustomWallpaper ? 'Свои обои' : appearance.wallpaperPreset.name}',
                    ),
                    trailing: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: appearance.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24),
                      ),
                    ),
                    onTap: () => context.push('/settings/appearance'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionLabel('Стикеры'),
            _Card(
              child: ListTile(
                leading: const Icon(Icons.emoji_emotions_outlined),
                title: const Text('Стикер-паки'),
                subtitle: const Text('Создание и загрузка своих стикеров'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/stickers'),
              ),
            ),
            const SizedBox(height: 22),
            const _SectionLabel('Сервер'),
            _Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.dns_rounded),
                    title: Text(profile?.displayName ?? 'Сервер не выбран'),
                    subtitle: Text(
                      profile?.baseUrl ?? '—',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: ConnectionBadge(status: status, compact: true),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.swap_horiz_rounded),
                    title: const Text('Сменить сервер'),
                    subtitle: const Text('Профили и аккаунты'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.go('/servers'),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text('Политика конфиденциальности'),
                    subtitle: const Text('Политика этого сервера'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: profile == null
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PrivacyScreen(profile: profile),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionLabel('Аккаунт'),
            _Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.devices_rounded),
                    title: const Text('Активные сессии'),
                    subtitle: const Text('Устройства с доступом к аккаунту'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/settings/sessions'),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(
                      Icons.logout_rounded,
                      color: FlashColors.red,
                    ),
                    title: const Text(
                      'Выйти из аккаунта',
                      style: TextStyle(color: FlashColors.red),
                    ),
                    subtitle: const Text('Сессия будет удалена с устройства'),
                    onTap: () => _confirmLogout(context, ref),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(
                      Icons.delete_forever_rounded,
                      color: FlashColors.red,
                    ),
                    title: const Text(
                      'Удалить аккаунт',
                      style: TextStyle(color: FlashColors.red),
                    ),
                    subtitle: const Text('Без возможности восстановления'),
                    onTap: () => _confirmDeleteAccount(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            const Center(
              child: Text(
                'Flash для Android · 1.0',
                style: TextStyle(color: FlashColors.textMuted, fontSize: 12),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  String _accentName(AppearanceState appearance) {
    for (final preset in accentPresets) {
      if (preset.hex.toUpperCase() == appearance.accentHex.toUpperCase()) {
        return preset.name;
      }
    }
    return 'Свой цвет';
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: FlashColors.surfaceHigh,
        title: const Text('Выйти?'),
        content: const Text('Для следующего входа понадобится логин и пароль.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Выйти',
              style: TextStyle(color: FlashColors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(appControllerProvider.notifier).logout();
  }

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: FlashColors.surfaceHigh,
        title: const Text('Удалить аккаунт?'),
        content: const Text(
          'Аккаунт, сообщения и данные будут удалены навсегда. Это действие '
          'нельзя отменить.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Удалить',
              style: TextStyle(color: FlashColors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final api = ref.read(apiClientProvider);
    if (api == null) return;
    try {
      await api.deleteAccount();
      await ref.read(appControllerProvider.notifier).logout(remote: false);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(0)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: FlashColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: FlashColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: FlashColors.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
