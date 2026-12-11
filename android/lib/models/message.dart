import '../core/json_utils.dart';

class MessageReaction {
  const MessageReaction({
    required this.emoji,
    required this.count,
    required this.users,
  });

  final String emoji;
  final int count;
  final List<String> users;

  bool isMine(String? userId) => userId != null && users.contains(userId);

  factory MessageReaction.fromJson(Map<String, dynamic> json) {
    final users = json['users'];
    return MessageReaction(
      emoji: asString(json['emoji']),
      count: asInt(json['count']),
      users: users is List
          ? users.map((item) => item.toString()).toList(growable: false)
          : const [],
    );
  }
}

class Message {
  const Message({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.senderUsername,
    required this.contentEncrypted,
    required this.iv,
    required this.createdAt,
    this.senderNameStyle,
    this.kind = 'text',
    this.duration = 0,
    this.text = '',
    this.fileId,
    this.fileName,
    this.fileMime,
    this.fileSize,
    this.replyTo,
    this.isSticker = false,
    this.isPinned = false,
    this.decryptionFailed = false,
    this.reactions = const [],
  });

  final String id;
  final String chatId;
  final String senderId;
  final String senderUsername;
  final String contentEncrypted;
  final String iv;
  final int createdAt;
  final String? senderNameStyle;
  final String kind;
  final int duration;
  final String text;
  final String? fileId;
  final String? fileName;
  final String? fileMime;
  final int? fileSize;
  final String? replyTo;

  bool get hasFile => fileId != null;
  bool get isImageAttachment => fileMime?.startsWith('image/') == true;
  bool get isVideoAttachment => fileMime?.startsWith('video/') == true;
  bool get isVoice => kind == 'voice';
  bool get isVideoNote => kind == 'video_note';
  bool get isMediaAttachment =>
      !isSticker && (isImageAttachment || isVideoAttachment);
  bool get canEdit => !isSticker && fileId == null;
  final bool isSticker;
  final bool isPinned;
  final bool decryptionFailed;
  final List<MessageReaction> reactions;

  Message copyWith({
    String? text,
    bool? decryptionFailed,
    List<MessageReaction>? reactions,
  }) {
    return Message(
      id: id,
      chatId: chatId,
      senderId: senderId,
      senderUsername: senderUsername,
      contentEncrypted: contentEncrypted,
      iv: iv,
      createdAt: createdAt,
      senderNameStyle: senderNameStyle,
      kind: kind,
      duration: duration,
      text: text ?? this.text,
      fileId: fileId,
      fileName: fileName,
      fileMime: fileMime,
      fileSize: fileSize,
      replyTo: replyTo,
      isSticker: isSticker,
      isPinned: isPinned,
      decryptionFailed: decryptionFailed ?? this.decryptionFailed,
      reactions: reactions ?? this.reactions,
    );
  }

  factory Message.fromJson(Map<String, dynamic> json) {
    final reactions = json['reactions'];
    return Message(
      id: asString(json['id']),
      chatId: asString(json['chat_id']),
      senderId: asString(json['sender_id']),
      senderUsername: asString(json['sender_username']),
      contentEncrypted: asString(json['content_encrypted']),
      iv: asString(json['iv']),
      createdAt: asInt(json['created_at']),
      senderNameStyle: asStringOrNull(json['sender_name_style']),
      kind: asString(json['kind'], 'text'),
      duration: asInt(json['duration']),
      fileId: asStringOrNull(json['file_id']),
      fileName: asStringOrNull(json['file_name']),
      fileMime: asStringOrNull(json['file_mime']),
      fileSize: json['file_size'] == null ? null : asInt(json['file_size']),
      replyTo: asStringOrNull(json['reply_to']),
      isSticker: json['is_sticker'] == true || asInt(json['is_sticker']) == 1,
      isPinned: json['is_pinned'] == true || asInt(json['is_pinned']) == 1,
      reactions: reactions is List
          ? reactions
                .whereType<Map>()
                .map(
                  (item) =>
                      MessageReaction.fromJson(item.cast<String, dynamic>()),
                )
                .toList(growable: false)
          : const [],
    );
  }
}
