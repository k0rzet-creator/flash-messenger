import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/errors.dart';
import '../core/theme.dart';
import '../state/app_controller.dart';
import '../state/chats_controller.dart';
import '../widgets/error_box.dart';
import '../widgets/user_avatar.dart';

class CreateChatScreen extends ConsumerStatefulWidget {
  const CreateChatScreen({super.key, this.initialType = 'group'});

  final String initialType;

  @override
  ConsumerState<CreateChatScreen> createState() => _CreateChatScreenState();
}

class _CreateChatScreenState extends ConsumerState<CreateChatScreen> {
  final _name = TextEditingController();
  final _bio = TextEditingController();
  final _username = TextEditingController();
  late String _kind = widget.initialType == 'channel' ? 'channel' : 'group';
  String? _avatarPath;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return;
    var path = picked.path;
    if (path == null) {
      try {
        final dir = Directory.systemTemp;
        final target = File('${dir.path}/${picked.name}');
        await target.writeAsBytes(await picked.readAsBytes(), flush: true);
        path = target.path;
      } catch (_) {
        path = null;
      }
    }
    if (path != null) setState(() => _avatarPath = path);
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Введите название');
      return;
    }
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final chatId = await api.createChat(
        name: name,
        type: _kind,
        bio: _bio.text.trim(),
        username: _username.text.trim().toLowerCase(),
      );
      if (_avatarPath != null) {
        try {
          await api.uploadChatAvatar(chatId, _avatarPath!);
        } catch (_) {
          // Аватар необязателен, не мешаем созданию.
        }
      }
      await ref.read(chatsControllerProvider.notifier).refresh();
      if (!mounted) return;
      context.pop();
      context.push('/chats/$chatId');
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Не удалось создать: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isChannel = _kind == 'channel';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Назад',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(isChannel ? 'Новый канал' : 'Новая группа'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Создать'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'group',
                label: Text('Группа'),
                icon: Icon(Icons.groups_rounded),
              ),
              ButtonSegment(
                value: 'channel',
                label: Text('Канал'),
                icon: Icon(Icons.campaign_rounded),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: _busy
                ? null
                : (value) => setState(() => _kind = value.first),
          ),
          const SizedBox(height: 20),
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
                          ? Image.file(File(_avatarPath!), fit: BoxFit.cover)
                          : UserAvatar(
                              name: _name.text.isEmpty
                                  ? (isChannel ? 'К' : 'Г')
                                  : _name.text,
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
              'Нажмите, чтобы выбрать аватар',
              style: TextStyle(color: FlashColors.textSecondary, fontSize: 12),
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _name,
            enabled: !_busy,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Название',
              hintText: isChannel ? 'Например, Flash News' : 'Например, Друзья',
              prefixIcon: const Icon(Icons.drive_file_rename_outline_rounded),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bio,
            enabled: !_busy,
            minLines: 2,
            maxLines: 4,
            maxLength: 130,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Описание',
              hintText: 'О чём этот чат (необязательно)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _username,
            enabled: !_busy,
            autocorrect: false,
            maxLength: 32,
            decoration: const InputDecoration(
              labelText: 'Публичный username',
              hintText: 'flash_news (необязательно)',
              prefixIcon: Icon(Icons.alternate_email_rounded),
              helperText: 'Латиница, цифры и _. Позволяет найти чат по @username',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 4),
            ErrorBox(message: _error!),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(isChannel ? 'Создать канал' : 'Создать группу'),
          ),
        ],
      ),
    );
  }
}
