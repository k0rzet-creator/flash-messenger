import '../core/json_utils.dart';

class Sticker {
  const Sticker({required this.id, required this.fileId});

  final String id;
  final String fileId;

  factory Sticker.fromJson(Map<String, dynamic> json) {
    return Sticker(id: asString(json['id']), fileId: asString(json['file_id']));
  }
}

class StickerPack {
  const StickerPack({
    required this.id,
    required this.name,
    required this.creatorId,
    required this.isMine,
    required this.isSubscribed,
    required this.stickers,
  });

  final String id;
  final String name;
  final String creatorId;
  final bool isMine;
  final bool isSubscribed;
  final List<Sticker> stickers;

  factory StickerPack.fromJson(Map<String, dynamic> json) {
    final stickers = json['stickers'];
    return StickerPack(
      id: asString(json['id']),
      name: asString(json['name'], 'Стикеры'),
      creatorId: asString(json['creator_id']),
      isMine: json['is_mine'] == true,
      isSubscribed: json['is_subscribed'] == true,
      stickers: stickers is List
          ? stickers
                .whereType<Map>()
                .map((item) => Sticker.fromJson(item.cast<String, dynamic>()))
                .where((sticker) => sticker.fileId.isNotEmpty)
                .toList(growable: false)
          : const [],
    );
  }
}
