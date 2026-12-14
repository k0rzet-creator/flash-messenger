import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/errors.dart';
import '../core/theme.dart';
import '../models/chat_info.dart';
import '../state/app_controller.dart';

class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  List<SessionInfo> _sessions = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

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
      final sessions = await api.fetchSessions();
      if (!mounted) return;
      setState(() => _sessions = sessions);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error is ApiException ? error.message : '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _revoke(SessionInfo session) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() => _busy = true);
    try {
      await api.revokeSession(session.id);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Сессия завершена: ${session.platformLabel}')),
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

  Future<void> _revokeOthers() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Выйти на всех устройствах?'),
        content: const Text(
          'Все сессии, кроме текущей, будут завершены. На других устройствах '
          'потребуется войти снова.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: FlashColors.red),
            child: const Text('Завершить'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() => _busy = true);
    try {
      final count = await api.revokeOtherSessions();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? 'Завершено сессий: $count'
                : 'Других активных сессий нет',
          ),
        ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Назад',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Активные сессии'),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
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
              OutlinedButton(onPressed: _load, child: const Text('Повторить')),
            ],
          ),
        ),
      );
    }
    final hasOthers = _sessions.any((s) => !s.current);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 4, 4, 12),
          child: Text(
            'Устройства и приложения, где выполнен вход в ваш аккаунт. '
            'Если видите незнакомую сессию — завершите её.',
            style: TextStyle(
              color: FlashColors.textSecondary,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
        ),
        ..._sessions.map((session) => _SessionTile(
              session: session,
              busy: _busy,
              onRevoke: () => _revoke(session),
            )),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: (_busy || !hasOthers) ? null : _revokeOthers,
          style: OutlinedButton.styleFrom(
            foregroundColor: FlashColors.red,
            side: const BorderSide(color: FlashColors.red),
          ),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text('Выйти на всех других устройствах'),
        ),
      ],
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.busy,
    required this.onRevoke,
  });

  final SessionInfo session;
  final bool busy;
  final VoidCallback onRevoke;

  static final _dateFormat = DateFormat('dd.MM.yyyy · HH:mm');

  @override
  Widget build(BuildContext context) {
    final lastSeen = DateTime.fromMillisecondsSinceEpoch(session.lastSeen);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FlashColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: session.current
              ? Theme.of(context).colorScheme.primary
              : FlashColors.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            _platformIcon(session.platform),
            size: 28,
            color: session.current
                ? Theme.of(context).colorScheme.primary
                : FlashColors.textSecondary,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        session.platformLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (session.current) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'это устройство',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if ((session.ip ?? '').isNotEmpty) session.ip!,
                    'активна ${_dateFormat.format(lastSeen)}',
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: FlashColors.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          if (!session.current)
            IconButton(
              tooltip: 'Завершить сессию',
              onPressed: busy ? null : onRevoke,
              icon: const Icon(
                Icons.logout_rounded,
                size: 20,
                color: FlashColors.red,
              ),
            ),
        ],
      ),
    );
  }

  IconData _platformIcon(String? platform) {
    switch ((platform ?? '').toLowerCase()) {
      case 'android':
      case 'ios':
        return Icons.smartphone_rounded;
      case 'windows':
      case 'macos':
      case 'linux':
        return Icons.computer_rounded;
      default:
        return Icons.public_rounded;
    }
  }
}
