import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_updater.dart';
import '../core/i18n.dart';
import '../state/app_controller.dart';

/// Checks the active server for a newer Android build a few seconds after
/// login and offers an optional update. Nothing is ever forced: the user can
/// always choose "Later" and keep using the current version.
class UpdatePromptHost extends ConsumerStatefulWidget {
  const UpdatePromptHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdatePromptHost> createState() => _UpdatePromptHostState();
}

class _UpdatePromptHostState extends ConsumerState<UpdatePromptHost> {
  Timer? _timer;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _schedule(const Duration(seconds: 4));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      if (mounted) unawaited(_check(force: false));
    });
  }

  Future<void> _check({required bool force}) async {
    if (_running) return;
    final app = ref.read(appControllerProvider).value;
    final profile = app?.activeProfile;
    if (profile == null || app?.user == null) return;
    _running = true;
    try {
      final info = await fetchAppUpdate(profile.baseUrl);
      if (info == null || !info.isNewerThanCurrent) return;
      if (!force && await isUpdatePostponed(info.build)) return;
      if (!mounted) return;
      await showUpdateDialog(context, info);
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appControllerProvider, (previous, next) {
      final hadUser = previous?.value?.user != null;
      final hasUser = next.value?.user != null;
      if (hasUser && !hadUser) {
        _schedule(const Duration(seconds: 3));
      } else if (!hasUser) {
        _timer?.cancel();
      }
    });
    return widget.child;
  }
}

/// Shows the optional update dialog. Returns true if the user chose to update.
Future<bool> showUpdateDialog(
  BuildContext context,
  AppUpdateInfo info,
) async {
  final english = AppLang.isEn;
  final notes = info.notes(english);
  final shouldUpdate = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        icon: Icon(Icons.system_update_rounded, color: scheme.primary),
        title: Text(tr('Доступно обновление', 'Update available')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Версия ${info.version} (сборка ${info.build}). Установлена $kAppVersionName (сборка $kAppVersionBuild).',
                'Version ${info.version} (build ${info.build}). Installed: $kAppVersionName (build $kAppVersionBuild).',
              ),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(notes, style: const TextStyle(height: 1.4)),
            ],
            const SizedBox(height: 12),
            Text(
              tr(
                'Обновление необязательное — можно установить позже и продолжить пользоваться текущей версией.',
                'This update is optional — you can install it later and keep using the current version.',
              ),
              style: TextStyle(
                fontSize: 12.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('Позже', 'Later')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('Обновить', 'Update')),
          ),
        ],
      );
    },
  );
  if (shouldUpdate == true) {
    if (context.mounted) {
      await showUpdateDownloadDialog(context, info);
    }
    return true;
  }
  await postponeUpdate(info.build);
  return false;
}

/// Manual check from Settings -> About.
Future<void> checkForUpdatesManually(BuildContext context, WidgetRef ref) async {
  final app = ref.read(appControllerProvider).value;
  final profile = app?.activeProfile;
  final messenger = ScaffoldMessenger.of(context);
  if (profile == null) {
    messenger.showSnackBar(
      SnackBar(content: Text(tr('Сначала подключитесь к серверу', 'Connect to a server first'))),
    );
    return;
  }
  messenger.showSnackBar(
    SnackBar(content: Text(tr('Проверяем обновления…', 'Checking for updates…'))),
  );
  final info = await fetchAppUpdate(profile.baseUrl);
  if (!context.mounted) return;
  if (info == null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'Не удалось проверить обновления. Попробуйте позже.',
            'Could not check for updates. Please try again later.',
          ),
        ),
      ),
    );
    return;
  }
  if (!info.isNewerThanCurrent) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'Установлена последняя версия ($kAppVersionName)',
            'You already have the latest version ($kAppVersionName)',
          ),
        ),
      ),
    );
    return;
  }
  await showUpdateDialog(context, info);
}

Future<void> showUpdateDownloadDialog(
  BuildContext context,
  AppUpdateInfo info,
) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateProgressDialog(info: info),
  );
}

class _UpdateProgressDialog extends StatefulWidget {
  const _UpdateProgressDialog({required this.info});

  final AppUpdateInfo info;

  @override
  State<_UpdateProgressDialog> createState() => _UpdateProgressDialogState();
}

class _UpdateProgressDialogState extends State<_UpdateProgressDialog> {
  double? _progress;
  String? _error;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final result = await downloadAndInstallUpdate(
      widget.info,
      onProgress: (received, total) {
        if (!mounted || total <= 0) return;
        setState(() => _progress = (received / total).clamp(0, 1).toDouble());
      },
    );
    if (!mounted) return;
    if (result.ok) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(tr('Загрузка обновления', 'Downloading update')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_error == null) ...[
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 14),
            Text(
              _progress == null
                  ? tr('Подключение к серверу…', 'Connecting to the server…')
                  : tr(
                      'Загружено ${(_progress! * 100).round()}%',
                      'Downloaded ${(_progress! * 100).round()}%',
                    ),
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'После загрузки откроется системный установщик. Подтвердите установку вручную.',
                'The system installer will open after the download. Please confirm the installation there.',
              ),
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ] else ...[
            Icon(Icons.error_outline_rounded, color: scheme.error, size: 32),
            const SizedBox(height: 10),
            Text(
              tr('Не удалось установить обновление', 'Could not install the update'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              _error!,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
      actions: [
        if (!_busy || _error != null)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Закрыть', 'Close')),
          )
        else
          TextButton(
            onPressed: _busy ? () => Navigator.of(context).pop() : null,
            child: Text(tr('Скрыть', 'Hide')),
          ),
      ],
    );
  }
}
