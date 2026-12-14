import '../core/json_utils.dart';

class ChatMember {
  const ChatMember({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.isMuted,
    this.avatarUrl,
    this.badge,
    this.nameStyle,
  });

  final String id;
  final String username;
  final String displayName;
  final String role;
  final bool isMuted;
  final String? avatarUrl;
  final String? badge;
  final String? nameStyle;

  bool get isAdmin => role == 'admin';
  String get label => displayName.trim().isNotEmpty ? displayName : username;

  factory ChatMember.fromJson(Map<String, dynamic> json) {
    return ChatMember(
      id: asString(json['id']),
      username: asString(json['username']),
      displayName: asString(json['display_name']),
      role: asString(json['role'], 'member'),
      isMuted: asBool(json['is_muted']),
      avatarUrl: asStringOrNull(json['avatar_url']),
      badge: asStringOrNull(json['badge']),
      nameStyle: asStringOrNull(json['name_style']),
    );
  }
}

class ChatInfo {
  const ChatInfo({
    required this.id,
    required this.type,
    required this.name,
    required this.bio,
    required this.username,
    required this.inviteCode,
    required this.isPublic,
    required this.myRole,
    required this.members,
    this.avatarUrl,
    this.createdBy,
  });

  final String id;
  final String type;
  final String name;
  final String bio;
  final String username;
  final String inviteCode;
  final bool isPublic;
  final String myRole;
  final List<ChatMember> members;
  final String? avatarUrl;
  final String? createdBy;

  bool get isAdmin => myRole == 'admin';
  bool get isChannel => type == 'channel';

  ChatMember? get owner {
    for (final member in members) {
      if (member.id == createdBy) return member;
    }
    return null;
  }

  factory ChatInfo.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'];
    return ChatInfo(
      id: asString(json['id']),
      type: asString(json['type'], 'group'),
      name: asString(json['name']),
      bio: asString(json['bio']),
      username: asString(json['username']),
      inviteCode: asString(json['invite_code']),
      isPublic: asBool(json['is_public']),
      myRole: asString(json['my_role'], 'member'),
      createdBy: asStringOrNull(json['created_by']),
      avatarUrl: asStringOrNull(json['avatar_url']),
      members: rawMembers is List
          ? rawMembers
                .whereType<Map>()
                .map((item) => ChatMember.fromJson(item.cast<String, dynamic>()))
                .toList(growable: false)
          : const [],
    );
  }
}

class SessionInfo {
  const SessionInfo({
    required this.id,
    required this.createdAt,
    required this.lastSeen,
    required this.current,
    this.ip,
    this.platform,
    this.userAgent,
  });

  final String id;
  final int createdAt;
  final int lastSeen;
  final bool current;
  final String? ip;
  final String? platform;
  final String? userAgent;

  String get platformLabel {
    switch ((platform ?? '').toLowerCase()) {
      case 'android':
        return 'Android';
      case 'ios':
        return 'iOS';
      case 'windows':
        return 'Windows';
      case 'macos':
        return 'macOS';
      case 'linux':
        return 'Linux';
      case 'web':
        return 'Веб-браузер';
      default:
        return 'Устройство';
    }
  }

  factory SessionInfo.fromJson(Map<String, dynamic> json) {
    return SessionInfo(
      id: asString(json['id']),
      createdAt: asInt(json['created_at']),
      lastSeen: asInt(json['last_seen']),
      current: json['current'] == true,
      ip: asStringOrNull(json['ip']),
      platform: asStringOrNull(json['platform']),
      userAgent: asStringOrNull(json['user_agent']),
    );
  }
}

class SearchResult {
  const SearchResult({
    required this.id,
    required this.title,
    required this.type,
    this.username,
    this.bio,
    this.avatarUrl,
  });

  final String id;
  final String title;
  final String type;
  final String? username;
  final String? bio;
  final String? avatarUrl;

  String get typeLabel => switch (type) {
    'user' => 'Пользователь',
    'channel' => 'Канал',
    'group' => 'Группа',
    _ => 'Чат',
  };

  factory SearchResult.fromJson(Map<String, dynamic> json, String tab) {
    final isUser = tab == 'users';
    final chatType = isUser
        ? 'user'
        : asString(json['type'], tab == 'channels' ? 'channel' : 'group');
    final title = isUser
        ? (asString(json['display_name']).trim().isNotEmpty
              ? asString(json['display_name'])
              : asString(json['username']))
        : asString(json['name']);
    return SearchResult(
      id: asString(json['id']),
      title: title,
      type: chatType,
      username: asStringOrNull(json['username']),
      bio: asStringOrNull(json['bio']),
      avatarUrl: asStringOrNull(json['avatar_url']),
    );
  }
}
