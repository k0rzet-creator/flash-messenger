import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/errors.dart';
import '../core/theme.dart';
import '../models/chat.dart';
import '../models/chat_info.dart';
import '../models/server_profile.dart';
import '../state/app_controller.dart';
import '../state/chats_controller.dart';
import '../widgets/user_avatar.dart';

const _searchTabs = <({String id, String label})>[
  (id: 'chats', label: 'Чаты'),
  (id: 'users', label: 'Люди'),
  (id: 'groups', label: 'Группы'),
  (id: 'channels', label: 'Каналы'),
];

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  String _tab = 'chats';
  String _query = '';
  bool _loading = false;
  String _error = '';
  List<SearchResult> _results = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 260), () {
      setState(() => _query = value.trim());
      _search();
    });
  }

  Future<void> _search() async {
    final query = _query;
    if (query.isEmpty) {
      setState(() {
        _results = const [];
        _error = '';
        _loading = false;
      });
      return;
    }
    if (_tab == 'chats') {
      final chats = ref.read(chatsControllerProvider).value ?? const <Chat>[];
      final lower = query.toLowerCase();
      final local = chats
          .where((chat) {
            final title = chat.title.toLowerCase();
            final username = (chat.otherUser?.username ?? '').toLowerCase();
            return title.contains(lower) || username.contains(lower);
          })
          .map(
            (chat) => SearchResult(
              id: chat.id,
              title: chat.title,
              type: chat.type,
              username: chat.otherUser?.username,
              bio: chat.bio,
              avatarUrl: chat.displayAvatarUrl,
            ),
          )
          .toList(growable: false);
      setState(() {
        _results = local;
        _error = '';
        _loading = false;
      });
      return;
    }
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final data = await api.search(query, type: _tab);
      if (!mounted) return;
      setState(() {
        _results = data
            .map((item) => SearchResult.fromJson(item, _tab))
            .where((item) => item.id.isNotEmpty)
            .toList(growable: false);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is ApiException ? error.message : 'Ошибка поиска';
        _results = const [];
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(SearchResult result) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    try {
      if (_tab == 'users') {
        final chatId = await api.createDirectChat(result.id);
        await ref.read(chatsControllerProvider.notifier).refresh();
        if (!mounted) return;
        context.push('/chats/$chatId');
        return;
      }
      if (_tab == 'groups' || _tab == 'channels') {
        final chats = ref.read(chatsControllerProvider).value ?? const <Chat>[];
        final local = chats.firstWhereOrNull((chat) => chat.id == result.id);
        if (local != null) {
          if (!mounted) return;
          context.push('/chats/${local.id}', extra: local);
          return;
        }
        final username = result.username;
        if (username == null || username.isEmpty) {
          throw const ApiException('Этот чат нельзя открыть по username');
        }
        final chatId = await api.joinChat(username: username);
        await ref.read(chatsControllerProvider.notifier).refresh();
        if (!mounted) return;
        context.push('/chats/$chatId');
        return;
      }
      final chats = ref.read(chatsControllerProvider).value ?? const <Chat>[];
      final local = chats.firstWhereOrNull((chat) => chat.id == result.id);
      if (!mounted) return;
      context.push('/chats/${result.id}', extra: local);
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiException ? error.message : 'Не удалось открыть';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(appControllerProvider).value?.activeProfile;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Назад',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          focusNode: _focus,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          onSubmitted: (_) => _search(),
          decoration: const InputDecoration(
            hintText: 'Поиск чатов и людей',
            border: InputBorder.none,
          ),
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Очистить',
              onPressed: () {
                _controller.clear();
                _onChanged('');
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              children: [
                for (final tab in _searchTabs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(tab.label),
                      selected: _tab == tab.id,
                      onSelected: (_) {
                        setState(() => _tab = tab.id);
                        _search();
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: _buildBody(profile),
    );
  }

  Widget _buildBody(ServerProfile? profile) {
    if (_query.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Найди чат, группу, канал или человека.\n'
            'Публичные группы и каналы можно открыть по username.',
            textAlign: TextAlign.center,
            style: TextStyle(color: FlashColors.textSecondary, height: 1.5),
          ),
        ),
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(_error, textAlign: TextAlign.center),
        ),
      );
    }
    if (_results.isEmpty) {
      return const Center(
        child: Text(
          'Ничего не найдено',
          style: TextStyle(color: FlashColors.textSecondary),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final item = _results[index];
        final avatar = profile?.resolveFileUrl(item.avatarUrl);
        return Material(
          color: FlashColors.surface,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: UserAvatar(name: item.title, imageUrl: avatar, size: 44),
            title: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              [
                item.typeLabel,
                if (item.username != null && item.username!.isNotEmpty)
                  '@${item.username}',
                if (item.bio != null && item.bio!.isNotEmpty) item.bio!,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: FlashColors.textMuted,
            ),
            onTap: () => _open(item),
          ),
        );
      },
    );
  }
}
