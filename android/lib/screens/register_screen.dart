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

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _username = TextEditingController();
  final _displayName = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  bool _accepted = false;
  String? _error;

  void _openPrivacy() {
    final profile = ref.read(appControllerProvider).value?.activeProfile;
    if (profile == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PrivacyScreen(profile: profile),
      ),
    );
  }

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final profile = ref.read(appControllerProvider).value?.activeProfile;
    if (profile == null) return;

    final username = _username.text.trim();
    final displayName = _displayName.text.trim();
    final password = _password.text;
    final confirm = _confirm.text;

    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Введите логин и пароль');
      return;
    }
    if (username.length < 3) {
      setState(() => _error = 'Логин должен быть не короче 3 символов');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Пароль должен быть не короче 6 символов');
      return;
    }
    if (password != confirm) {
      setState(() => _error = 'Пароли не совпадают');
      return;
    }
    if (!_accepted) {
      setState(
        () => _error =
            'Чтобы зарегистрироваться, примите политику конфиденциальности сервера',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final api = ApiClient(profile: profile);
      final info = await api.serverInfo();
      if (!info.registrationOpen) {
        throw const ApiException('Регистрация на этом сервере закрыта');
      }
      if (info.captchaEnabled) {
        throw const ApiException(
          'Сервер требует капчу. Регистрация из мобильного приложения пока недоступна.',
        );
      }
      final connectToken = await api.connect();
      final authorized = ApiClient(
        profile: profile,
        connectToken: connectToken,
      );
      final session = await authorized.register(
        username: username,
        password: password,
        displayName: displayName,
      );

      await ref
          .read(appControllerProvider.notifier)
          .saveSession(
            token: session.token,
            user: session.user,
            connectToken: connectToken,
            username: session.user.username,
          );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Не удалось зарегистрироваться: $error');
      }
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
                    onPressed: () => context.go('/login'),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const Expanded(
                    child: Text(
                      'Регистрация',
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
                          'Создать аккаунт',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Сервер ${profile.displayName}',
                          style: const TextStyle(
                            color: FlashColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 22),
                        TextField(
                          controller: _username,
                          enabled: !_busy,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Логин',
                            hintText: 'username',
                            prefixIcon: Icon(Icons.alternate_email_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _displayName,
                          enabled: !_busy,
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Имя',
                            hintText: 'Как вас показывать',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _password,
                          enabled: !_busy,
                          obscureText: _obscure,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: 'Пароль',
                            helperText: 'Минимум 6 символов',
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
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confirm,
                          enabled: !_busy,
                          obscureText: _obscure,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) {
                            if (!_busy) _submit();
                          },
                          decoration: const InputDecoration(
                            labelText: 'Повторите пароль',
                            prefixIcon: Icon(Icons.lock_reset_rounded),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          ErrorBox(message: _error!),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                value: _accepted,
                                onChanged: _busy
                                    ? null
                                    : (value) => setState(
                                        () => _accepted = value ?? false,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Text(
                                      'Я принимаю',
                                      style: TextStyle(
                                        color: FlashColors.textSecondary,
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _busy ? null : _openPrivacy,
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        minimumSize: const Size(0, 28),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text(
                                        'политику конфиденциальности',
                                        style: TextStyle(fontSize: 13),
                                      ),
                                    ),
                                    const Text(
                                      'этого сервера',
                                      style: TextStyle(
                                        color: FlashColors.textSecondary,
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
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
                              : const Text('Зарегистрироваться'),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy ? null : () => context.go('/login'),
                          child: const Text('Уже есть аккаунт? Войти'),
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
