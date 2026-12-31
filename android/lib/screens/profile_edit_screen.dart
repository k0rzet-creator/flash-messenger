import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../core/custom_status.dart';
import '../core/errors.dart';
import '../core/theme.dart';
import '../core/user_name_style.dart';
import '../state/app_controller.dart';
import '../widgets/error_box.dart';
import '../widgets/user_avatar.dart';

class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  final _username = TextEditingController();
  final _displayName = TextEditingController();
  final _bio = TextEditingController();
  final _status = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _avatarPath;
  String _nameStyle = '';

  @override
  void initState() {
    super.initState();
    final user = ref.read(appControllerProvider).value?.user;
    _username.text = user?.username ?? '';
    _displayName.text = user?.displayName ?? '';
    _bio.text = user?.bio ?? '';
    _nameStyle = user?.nameStyle ?? '';
    CustomStatus.load().then((value) {
      if (mounted) _status.text = value;
    });
  }

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    _bio.dispose();
    _status.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return;
    var path = picked.path;
    if (path == null) {
      try {
        final dir = await getTemporaryDirectory();
        final target = File('${dir.path}/${picked.name}');
        await target.writeAsBytes(await picked.readAsBytes(), flush: true);
        path = target.path;
      } catch (_) {
        path = null;
      }
    }
    if (path != null) setState(() => _avatarPath = path);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final app = ref.read(appControllerProvider).value;
    final api = ref.read(apiClientProvider);
    if (app?.user == null || api == null) return;

    final username = _username.text.trim();
    if (username.length < 3) {
      setState(() => _error = 'Логин должен быть не короче 3 символов');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      var user = await api.updateProfile(
        username: username,
        displayName: _displayName.text.trim(),
        bio: _bio.text.trim(),
        nameStyle: _nameStyle,
      );
      await CustomStatus.save(_status.text);
      if (_avatarPath != null) {
        final avatarUrl = await api.uploadAvatar(_avatarPath!);
        user = user.copyWith(avatarUrl: avatarUrl);
      }
      await ref.read(appControllerProvider.notifier).updateUser(user);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Профиль обновлён')));
      context.pop();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Не удалось сохранить: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider).value;
    final user = app?.user;
    final avatarUrl = app?.activeProfile?.resolveFileUrl(user?.avatarUrl);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Назад',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Профиль'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Сохранить'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Center(
            child: GestureDetector(
              onTap: _busy ? null : _pickAvatar,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipOval(
                    child: SizedBox(
                      width: 108,
                      height: 108,
                      child: _avatarPath != null
                          ? Image.file(
                              File(_avatarPath!),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => UserAvatar(
                                name: user?.label ?? 'Я',
                                imageUrl: avatarUrl,
                                size: 108,
                              ),
                            )
                          : UserAvatar(
                              name: user?.label ?? 'Я',
                              imageUrl: avatarUrl,
                              size: 108,
                            ),
                    ),
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: FlashColors.bg, width: 3),
                      ),
                      child: const Icon(
                        Icons.photo_camera_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Нажмите, чтобы сменить фото',
              style: TextStyle(color: FlashColors.textSecondary, fontSize: 12),
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _displayName,
            enabled: !_busy,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            maxLength: 50,
            decoration: const InputDecoration(
              labelText: 'Имя',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _username,
            enabled: !_busy,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            maxLength: 32,
            decoration: const InputDecoration(
              labelText: 'Логин',
              prefixIcon: Icon(Icons.alternate_email_rounded),
              helperText: 'Латиница, цифры и _',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bio,
            enabled: !_busy,
            minLines: 2,
            maxLines: 4,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'О себе',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _status,
            enabled: !_busy,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Статус',
              hintText: 'В сети',
              prefixIcon: Icon(Icons.bolt_rounded),
              helperText: 'Виден только на вашем экране',
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Стиль имени',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 2),
          const Text(
            'Его увидят все в чатах и профиле',
            style: TextStyle(color: FlashColors.textSecondary, fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _displayName,
            builder: (context, displayValue, _) {
              return ValueListenableBuilder<TextEditingValue>(
                valueListenable: _username,
                builder: (context, usernameValue, _) {
                  final display = displayValue.text.trim();
                  final login = usernameValue.text.trim();
                  final previewName = display.isNotEmpty
                      ? display
                      : (login.isNotEmpty ? '@$login' : 'Имя');
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        label: Text(previewName),
                        selected: _nameStyle.isEmpty,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() => _nameStyle = ''),
                      ),
                      for (final style in userNameStyles)
                        FilterChip(
                          label: StyledUserName(
                            previewName,
                            styleId: style.id,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          selected: _nameStyle == style.id,
                          onSelected: _busy
                              ? null
                              : (_) => setState(() => _nameStyle = style.id),
                        ),
                    ],
                  );
                },
              );
            },
          ),
          const SizedBox(height: 8),
          if (_error != null) ErrorBox(message: _error!),
          const SizedBox(height: 16),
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
                : const Text('Сохранить изменения'),
          ),
        ],
      ),
    );
  }
}
