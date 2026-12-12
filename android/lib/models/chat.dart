import '../core/json_utils.dart';

class ChatUser {
  const ChatUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.lastSeen,
    this.avatarUrl,
    this.badge,
    this.nameStyle,
  });

  final String id;
  final String username;
  final String displayName;
  final int lastSeen;
  final String? avatarUrl;
  final String? badge;
  final String? nameStyle;

  String get label => displayName.trim().isNotEmpty ? displayName : username;

  factory ChatUser.fromJson(Map<String, dynamic> json) {
    final username = asString(json['username']);
    final displayName = asString(json['display_name']);
    return ChatUser(
      id: asString(json['id']),
      username: username,
      displayName: displayName.trim().isEmpty ? username : displayName,
      lastSeen: asInt(json['last_seen']),
      avatarUrl: asStringOrNull(json['avatar_url']),
      badge: asStringOrNull(json['badge']),
      nameStyle: asStringOrNull(json['name_style']),
    );
  }
}

class Chat {
  const Chat({
    required this.id,
    required this.type,
    required this.createdAt,
    required this.lastReadAt,
    required this.isPinned,
    required this.isBlocked,
    required this.role,
    required this.isMuted,
    required this.unread,
    this.name,
    this.avatarUrl,
    this.bio,
    this.otherUser,
    this.lastActivityAt,
  });

  final String id;
  final String type;
  final int createdAt;
  final int lastReadAt;
  final bool isPinned;
  final bool isBlocked;
  final String role;
  final bool isMuted;
  final int unread;
  final String? name;
  final String? avatarUrl;
  final String? bio;
  final ChatUser? otherUser;

  /// Локальная метка активности, чтобы поднимать чат наверх при новом сообщении.
  final int? lastActivityAt;

  bool get isDirect => type == 'direct';
  bool get isSaved => type == 'saved';

  String get title {
    if (isSaved) return 'Избранное';
    if (isDirect) return otherUser?.label ?? 'Чат';
    final value = name?.trim();
    if (value != null && value.isNotEmpty) return value;
    return type == 'channel' ? 'Канал' : 'Группа';
  }

  String? get displayAvatarUrl => isDirect ? otherUser?.avatarUrl : avatarUrl;

  String get typeLabel => switch (type) {
    'direct' => 'Личный чат',
    'saved' => 'Сохранённые сообщения',
    'channel' => 'Канал',
    _ => 'Группа',
  };

  int get sortTimestamp => lastActivityAt ?? createdAt;

  Chat copyWith({
    int? unread,
    bool? isPinned,
    bool? isBlocked,
    int? lastActivityAt,
  }) {
    return Chat(
      id: id,
      type: type,
      createdAt: createdAt,
      lastReadAt: lastReadAt,
      isPinned: isPinned ?? this.isPinned,
      isBlocked: isBlocked ?? this.isBlocked,
      role: role,
      isMuted: isMuted,
      unread: unread ?? this.unread,
      name: name,
      avatarUrl: avatarUrl,
      bio: bio,
      otherUser: otherUser,
      lastActivityAt: lastActivityAt ?? this.lastActivityAt,
    );
  }

  factory Chat.fromJson(Map<String, dynamic> json) {
    final other = json['other_user'];
    return Chat(
      id: asString(json['id']),
      type: asString(json['type'], 'direct'),
      createdAt: asInt(json['created_at']),
      lastReadAt: asInt(json['last_read_at']),
      isPinned: asBool(json['is_pinned']),
      isBlocked: asBool(json['is_blocked']),
      role: asString(json['role'], 'member'),
      isMuted: asBool(json['is_muted']),
      unread: asInt(json['unread']),
      name: asStringOrNull(json['name']),
      avatarUrl: asStringOrNull(json['avatar_url']),
      bio: asStringOrNull(json['bio']),
      otherUser: other is Map
          ? ChatUser.fromJson(other.cast<String, dynamic>())
          : null,
    );
  }
}
