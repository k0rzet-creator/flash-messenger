import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/custom_status.dart';
import '../core/i18n.dart';
import '../core/app_updater.dart';
import '../core/user_name_style.dart';
import '../state/app_controller.dart';
import '../state/appearance_controller.dart';
import '../state/presence.dart';
import '../widgets/connection_badge.dart';
import '../widgets/update_prompt.dart';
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
              title: Text(tr('Настройки', 'Settings')),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                child: Text(
                  tr('Настройки', 'Settings'),
                  style: const TextStyle(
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
                        name: user?.label ?? tr('Гость', 'Guest'),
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
                                    user?.label ?? tr('Не выполнен вход', 'Not signed in'),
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
                                      color: FlashTheme.selectedFill(context),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      user!.badge!,
                                      style: TextStyle(
                                        color: FlashTheme.onSelectedFill(context),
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
            _SectionLabel(tr('Язык', 'Language')),
            _Card(
              child: ListTile(
                leading: const Icon(Icons.translate_rounded),
                title: Text(tr('Язык интерфейса', 'Interface language')),
                subtitle: Text(appearance.isEnglish ? 'English' : 'Русский'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/settings/language'),
              ),
            ),
            const SizedBox(height: 22),
            _SectionLabel(tr('Оформление', 'Appearance')),
            _Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.palette_outlined),
                    title: Text(tr('Стиль, цвет, скругления и обои', 'Style, colour, radius and wallpaper')),
                    subtitle: Text(
                      '${appearance.isMaterialYou ? 'Material You' : 'Flash Dark'} · '
                      '${_accentName(appearance)} · ${appearance.radius.round()} px · '
                      '${appearance.hasCustomWallpaper ? tr('Свои обои', 'Custom wallpaper') : appearance.wallpaper == 'accent' ? tr('Фон в цвет акцента', 'Accent background') : tr('Обычный фон', 'Plain background')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
            _SectionLabel(tr('Стикеры', 'Stickers')),
            _Card(
              child: ListTile(
                leading: const Icon(Icons.emoji_emotions_outlined),
                title: Text(tr('Стикер-паки', 'Sticker packs')),
                subtitle: Text(tr('Создание и загрузка своих стикеров', 'Create and upload your own stickers')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/stickers'),
              ),
            ),
            const SizedBox(height: 22),
            _SectionLabel(tr('Сервер', 'Server')),
            _Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.dns_rounded),
                    title: Text(profile?.displayName ?? tr('Сервер не выбран', 'No server selected')),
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
                    title: Text(tr('Сменить сервер', 'Change server')),
                    subtitle: Text(tr('Профили и аккаунты', 'Profiles and accounts')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.go('/servers'),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: Text(tr('Политика конфиденциальности', 'Privacy policy')),
                    subtitle: Text(tr('Политика этого сервера', 'Policy of this server')),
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
            _SectionLabel(tr('Обновления', 'Updates')),
            _Card(
              child: ListTile(
                leading: Icon(Icons.system_update_rounded, color: Theme.of(context).colorScheme.primary),
                title: Text(tr('Проверить обновления', 'Check for updates')),
                subtitle: Text(
                  tr(
                    'Установлена версия $kAppVersionName (сборка $kAppVersionBuild). Обновления необязательны.',
                    'Installed version $kAppVersionName (build $kAppVersionBuild). Updates are optional.',
                  ),
                ),
                trailing: const Icon(Icons.refresh_rounded),
                onTap: () => checkForUpdatesManually(context, ref),
              ),
            ),
            const SizedBox(height: 22),
            _SectionLabel(tr('Аккаунт', 'Account')),
            _Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.devices_rounded),
                    title: Text(tr('Активные сессии', 'Active sessions')),
                    subtitle: Text(tr('Устройства с доступом к аккаунту', 'Devices with access to your account')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/settings/sessions'),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(
                      Icons.logout_rounded,
                      color: FlashColors.red,
                    ),
                    title: Text(
                      tr('Выйти из аккаунта', 'Sign out'),
                      style: const TextStyle(color: FlashColors.red),
                    ),
                    subtitle: Text(tr('Сессия будет удалена с устройства', 'The session will be removed from this device')),
                    onTap: () => _confirmLogout(context, ref),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(
                      Icons.delete_forever_rounded,
                      color: FlashColors.red,
                    ),
                    title: Text(
                      tr('Удалить аккаунт', 'Delete account'),
                      style: const TextStyle(color: FlashColors.red),
                    ),
                    subtitle: Text(tr('Без возможности восстановления', 'This cannot be undone')),
                    onTap: () => _confirmDeleteAccount(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Center(
              child: Text(
                'Flash · Android $kAppVersionName ($kAppVersionBuild)',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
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
    return tr('Свой цвет', 'Custom colour');
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Выйти?', 'Sign out?')),
        content: Text(
          tr(
            'Для следующего входа понадобится логин и пароль.',
            'You will need your username and password to sign in again.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              tr('Выйти', 'Sign out'),
              style: const TextStyle(color: FlashColors.red),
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
        title: Text(tr('Удалить аккаунт?', 'Delete account?')),
        content: Text(
          tr(
            'Аккаунт, сообщения и данные будут удалены навсегда. Это действие нельзя отменить.',
            'Your account, messages and data will be permanently deleted. This cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              tr('Удалить', 'Delete'),
              style: const TextStyle(color: FlashColors.red),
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(FlashTheme.radiusOf(context) + 4),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.25)),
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
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
