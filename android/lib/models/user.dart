import '../core/json_utils.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.bio,
    required this.lastSeen,
    required this.isAdmin,
    this.avatarUrl,
    this.badge,
  });

  final String id;
  final String username;
  final String displayName;
  final String bio;
  final int lastSeen;
  final bool isAdmin;
  final String? avatarUrl;
  final String? badge;

  String get label => displayName.trim().isNotEmpty ? displayName : username;

  AppUser copyWith({
    String? username,
    String? displayName,
    String? bio,
    String? avatarUrl,
  }) {
    return AppUser(
      id: id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      bio: bio ?? this.bio,
      lastSeen: lastSeen,
      isAdmin: isAdmin,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      badge: badge,
    );
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final username = asString(json['username']);
    final displayName = asString(json['display_name']);
    return AppUser(
      id: asString(json['id']),
      username: username,
      displayName: displayName.trim().isEmpty ? username : displayName,
      bio: asString(json['bio']),
      lastSeen: asInt(json['last_seen']),
      isAdmin: asBool(json['is_admin']),
      avatarUrl: asStringOrNull(json['avatar_url']),
      badge: asStringOrNull(json['badge']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'display_name': displayName,
    'bio': bio,
    'last_seen': lastSeen,
    'is_admin': isAdmin,
    'avatar_url': avatarUrl,
    'badge': badge,
  };
}
