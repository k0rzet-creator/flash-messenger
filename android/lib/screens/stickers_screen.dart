import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/sticker.dart';
import '../state/app_controller.dart';

final _stickerBytesProvider = FutureProvider.autoDispose
    .family<Uint8List, String>((ref, fileId) async {
      final api = ref.watch(apiClientProvider);
      if (api == null) throw StateError('Нет активной сессии');
      return api.downloadFile(fileId);
    });

class StickersScreen extends ConsumerStatefulWidget {
  const StickersScreen({super.key});

  @override
  ConsumerState<StickersScreen> createState() => _StickersScreenState();
}

class _StickersScreenState extends ConsumerState<StickersScreen> {
  late Future<List<StickerPack>> _future;
  String? _busyPackId;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<StickerPack>> _load() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return const [];
    return api.fetchStickerPacks();
  }

  void _reload() {
    setState(() => _future = _load());
  }

  Future<void> _createPack() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Новый стикер-пак'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 50,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Название пака'),
          onSubmitted: (value) =>
              Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    try {
      await api.createStickerPack(name);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Стикер-пак создан')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _addStickers(StickerPack pack) async {
    if (_busyPackId != null) return;
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    List<XFile> files;
    try {
      files = await ImagePicker().pickMultiImage(imageQuality: 92);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    if (files.isEmpty) return;
    setState(() => _busyPackId = pack.id);
    var added = 0;
    try {
      for (final file in files) {
        await api.addStickerToPack(
          packId: pack.id,
          path: file.path,
          fileName: file.name,
        );
        added++;
      }
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added == 1 ? 'Стикер добавлен' : 'Добавлено стикеров: $added',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось добавить стикер: $error')),
      );
      _reload();
    } finally {
      if (mounted) setState(() => _busyPackId = null);
    }
  }

  Future<void> _deletePack(StickerPack pack) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить стикер-пак?'),
        content: Text('«${pack.name}» будет удалён у всех пользователей.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: FlashColors.red),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    try {
      await api.deleteStickerPack(pack.id);
      if (!mounted) return;
      _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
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
        title: const Text('Стикеры'),
        actions: [
          IconButton(
            tooltip: 'Создать стикер-пак',
            onPressed: _createPack,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<StickerPack>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Не удалось загрузить стикеры\n${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: FlashColors.textSecondary),
                ),
              ),
            );
          }
          final packs = snapshot.data ?? const <StickerPack>[];
          if (packs.isEmpty) {
            return _EmptyStickers(onCreate: _createPack);
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            itemCount: packs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final pack = packs[index];
              return _PackCard(
                pack: pack,
                busy: _busyPackId == pack.id,
                onAdd: pack.isMine ? () => _addStickers(pack) : null,
                onDelete: pack.isMine ? () => _deletePack(pack) : null,
              );
            },
          );
        },
      ),
    );
  }
}

class _EmptyStickers extends StatelessWidget {
  const _EmptyStickers({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: FlashColors.surfaceHigh,
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(
                Icons.emoji_emotions_outlined,
                size: 38,
                color: FlashColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Пока нет стикер-паков',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Создайте свой пак или добавьте пак из чата, открыв чужой стикер.',
              textAlign: TextAlign.center,
              style: TextStyle(color: FlashColors.textSecondary),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Создать стикер-пак'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PackCard extends StatelessWidget {
  const _PackCard({
    required this.pack,
    required this.busy,
    this.onAdd,
    this.onDelete,
  });

  final StickerPack pack;
  final bool busy;
  final VoidCallback? onAdd;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: FlashColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: FlashColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pack.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${pack.stickers.length} стикеров'
                      '${pack.isMine ? ' · ваш пак' : ''}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: FlashColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Удалить пак',
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: FlashColors.red,
                  ),
                ),
            ],
          ),
          if (pack.stickers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'В паке пока нет стикеров',
                style: TextStyle(color: FlashColors.textSecondary),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final sticker in pack.stickers)
                    _StickerPreview(fileId: sticker.fileId),
                ],
              ),
            ),
          if (onAdd != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy ? null : onAdd,
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_photo_alternate_outlined, size: 19),
                label: Text(busy ? 'Загрузка…' : 'Добавить стикеры'),
              ),
            ),
        ],
      ),
    );
  }
}

class _StickerPreview extends ConsumerWidget {
  const _StickerPreview({required this.fileId});

  final String fileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytesAsync = ref.watch(_stickerBytesProvider(fileId));
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        final bytes = bytesAsync.value;
        if (bytes == null) return;
        showDialog<void>(
          context: context,
          barrierColor: Colors.black.withValues(alpha: 0.85),
          builder: (_) => GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: InteractiveViewer(
              child: Center(
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
          ),
        );
      },
      child: Container(
        width: 74,
        height: 74,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: FlashColors.surfaceHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        child: bytesAsync.when(
          loading: () => const Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (_, _) => const Icon(
            Icons.broken_image_outlined,
            color: FlashColors.textMuted,
          ),
          data: (bytes) => Image.memory(bytes, fit: BoxFit.contain),
        ),
      ),
    );
  }
}
