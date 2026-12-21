import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/errors.dart';
import '../core/theme.dart';
import '../services/api_client.dart';
import '../state/app_controller.dart';
import '../widgets/error_box.dart';
import '../widgets/flash_logo.dart';
import 'privacy_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(appControllerProvider).value?.activeProfile;
    _username.text = profile?.lastUsername ?? '';
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  void _openPrivacy() {
    final profile = ref.read(appControllerProvider).value?.activeProfile;
    if (profile == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PrivacyScreen(profile: profile),
      ),
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final profile = ref.read(appControllerProvider).value?.activeProfile;
    if (profile == null) return;

    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Введите логин и пароль');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final api = ApiClient(profile: profile);
      final info = await api.serverInfo();
      if (info.captchaEnabled) {
        throw const ApiException(
          'Сервер требует капчу. Вход из мобильного приложения пока недоступен.',
        );
      }
      final connectToken = await api.connect();
      final authorized = ApiClient(
        profile: profile,
        connectToken: connectToken,
      );
      final session = await authorized.login(
        username: username,
        password: password,
      );

      await ref
          .read(appControllerProvider.notifier)
          .saveSession(
            token: session.token,
            user: session.user,
            connectToken: connectToken,
            username: username,
          );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Не удалось войти: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(appControllerProvider).value?.activeProfile;
    if (profile == null) return const SizedBox.shrink();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Назад',
                    onPressed: () => context.go('/servers'),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const Expanded(
                    child: Text(
                      'Вход',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: FlashLogo(size: 64),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'С возвращением',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Войдите в аккаунт Flash на выбранном сервере.',
                          style: TextStyle(
                            color: FlashColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _ServerChip(
                          name: profile.displayName,
                          url: profile.baseUrl,
                          hasPassword: profile.serverPassword.isNotEmpty,
                        ),
                        const SizedBox(height: 22),
                        TextField(
                          controller: _username,
                          enabled: !_busy,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Логин',
                            hintText: 'username',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _password,
                          enabled: !_busy,
                          obscureText: _obscure,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) {
                            if (!_busy) _submit();
                          },
                          decoration: InputDecoration(
                            labelText: 'Пароль',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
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
                        const SizedBox(height: 22),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Войти'),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => context.go('/register'),
                          child: const Text('Нет аккаунта? Зарегистрироваться'),
                        ),
                        TextButton.icon(
                          onPressed: _busy ? null : _openPrivacy,
                          icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                          label: const Text(
                            'Политика конфиденциальности сервера',
                          ),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => context.go('/servers'),
                          child: const Text('Выбрать другой сервер'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerChip extends StatelessWidget {
  const _ServerChip({
    required this.name,
    required this.url,
    required this.hasPassword,
  });

  final String name;
  final String url;
  final bool hasPassword;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FlashColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: FlashColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              Icons.dns_rounded,
              color: Theme.of(context).colorScheme.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  url,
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
          if (hasPassword)
            const Tooltip(
              message: 'Пароль сервера сохранён',
              child: Icon(
                Icons.lock_rounded,
                size: 18,
                color: FlashColors.green,
              ),
            ),
        ],
      ),
    );
  }
}
