import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/errors.dart';
import '../core/theme.dart';
import '../models/server_profile.dart';
import '../services/api_client.dart';
import '../state/app_controller.dart';
import '../widgets/error_box.dart';
import '../widgets/flash_logo.dart';
import '../widgets/user_avatar.dart';

class ServersScreen extends ConsumerWidget {
  const ServersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider).value;
    final profiles = app?.profiles ?? const <ServerProfile>[];

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const FlashLogo(size: 46),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FlashWordmark(fontSize: 22),
                        SizedBox(height: 4),
                        Text(
                          'Ваши серверы',
                          style: TextStyle(
                            color: FlashColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Добавить сервер',
                    onPressed: () => _openProfileEditor(context, ref),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              Expanded(
                child: profiles.isEmpty
                    ? const _EmptyServers()
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: profiles.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final profile = profiles[index];
                          return _ServerCard(
                            profile: profile,
                            active: app?.activeProfileId == profile.id,
                            hasSession:
                                app?.activeProfileId == profile.id &&
                                app?.token != null,
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => _openProfileEditor(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Добавить сервер'),
              ),
              const SizedBox(height: 10),
              const Text(
                'Можно подключить несколько серверов и переключаться между ними.',
                textAlign: TextAlign.center,
                style: TextStyle(color: FlashColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 18),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _openProfileEditor(
  BuildContext context,
  WidgetRef ref, {
  ServerProfile? initial,
}) async {
  final saved = await showModalBottomSheet<ServerProfile>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ProfileEditorSheet(initial: initial),
  );
  if (saved == null || !context.mounted) return;

  final app = ref.read(appControllerProvider).value;
  if (app?.activeProfileId == saved.id) {
    context.go(app?.token != null ? '/chats' : '/login');
  } else {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Сервер обновлён')));
  }
}

class _EmptyServers extends StatelessWidget {
  const _EmptyServers();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: FlashColors.surfaceHigh,
                shape: BoxShape.circle,
                border: Border.all(color: FlashColors.border),
              ),
              child: const Icon(
                Icons.dns_rounded,
                size: 40,
                color: FlashColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Пока нет серверов',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 10),
            const Text(
              'Добавьте сервер Flash, чтобы войти в аккаунт.\n'
              'Официальный сервер: flash-msg.site',
              textAlign: TextAlign.center,
              style: TextStyle(color: FlashColors.textSecondary, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerCard extends ConsumerWidget {
  const _ServerCard({
    required this.profile,
    required this.active,
    required this.hasSession,
  });

  final ServerProfile profile;
  final bool active;
  final bool hasSession;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Material(
      color: FlashColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(context, ref),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active
                  ? Theme.of(context).colorScheme.primaryContainer
                  : FlashColors.border,
            ),
          ),
          child: Row(
            children: [
              UserAvatar(name: profile.displayName, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'активный',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      profile.baseUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: FlashColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    if (profile.lastUsername != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        '@${profile.lastUsername}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: FlashColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (hasSession)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: FlashColors.green,
                    size: 20,
                  ),
                ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, size: 20),
                onSelected: (value) async {
                  if (value == 'edit') {
                    await _openProfileEditor(context, ref, initial: profile);
                  } else if (value == 'delete') {
                    await _delete(context, ref);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'edit', child: Text('Изменить')),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Удалить',
                      style: TextStyle(color: FlashColors.red),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    await ref.read(appControllerProvider.notifier).selectProfile(profile.id);
    if (!context.mounted) return;
    final app = ref.read(appControllerProvider).value;
    context.go(app?.token != null ? '/chats' : '/login');
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: FlashColors.surfaceHigh,
        title: const Text('Удалить сервер?'),
        content: Text(
          'Профиль «${profile.displayName}» и сохранённая сессия будут удалены '
          'с этого устройства.',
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
    await ref.read(appControllerProvider.notifier).removeProfile(profile.id);
  }
}

class ProfileEditorSheet extends ConsumerStatefulWidget {
  const ProfileEditorSheet({super.key, this.initial});

  final ServerProfile? initial;

  @override
  ConsumerState<ProfileEditorSheet> createState() => _ProfileEditorSheetState();
}

class _ProfileEditorSheetState extends ConsumerState<ProfileEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _url;
  late final TextEditingController _password;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initial?.name ?? '');
    _url = TextEditingController(
      text: widget.initial?.baseUrl ?? 'https://flash-msg.site',
    );
    _password = TextEditingController(
      text: widget.initial?.serverPassword ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final url = ServerProfile.normalizeBaseUrl(_url.text);
    if (url.isEmpty) {
      setState(() => _error = 'Введите корректный адрес сервера');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final created = ServerProfile.create(
      name: _name.text,
      url: url,
      password: _password.text,
    );
    final initial = widget.initial;
    final candidate = initial == null
        ? created
        : ServerProfile(
            id: initial.id,
            name: created.name,
            baseUrl: created.baseUrl,
            serverPassword: created.serverPassword,
            createdAt: initial.createdAt,
            lastUsername: initial.lastUsername,
          );

    try {
      final api = ApiClient(profile: candidate);
      final info = await api.serverInfo();
      if (info.passwordRequired) {
        await api.connect();
      }
      final finalName = _name.text.trim().isEmpty
          ? info.name
          : _name.text.trim();
      final saved = candidate.copyWith(name: finalName);

      final controller = ref.read(appControllerProvider.notifier);
      if (initial == null) {
        await controller.addProfile(saved);
      } else {
        await controller.updateProfile(saved);
      }

      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось сохранить сервер: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.initial == null ? 'Новый сервер' : 'Настройки сервера',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            const Text(
              'Адрес Flash-сервера и пароль сервера, если он включён.',
              style: TextStyle(color: FlashColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 22),
            TextField(
              controller: _url,
              enabled: !_busy,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Адрес сервера',
                hintText: 'https://flash-msg.site',
                prefixIcon: Icon(Icons.link_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              enabled: !_busy,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Название (необязательно)',
                hintText: 'Например, Flash',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              enabled: !_busy,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _busy ? null : _save(),
              decoration: InputDecoration(
                labelText: 'Пароль сервера (если нужен)',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorBox(message: _error!),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Сохранить'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Отмена'),
            ),
          ],
        ),
      ),
    );
  }
}
