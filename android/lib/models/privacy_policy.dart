class PrivacySection {
  const PrivacySection({
    required this.title,
    this.paragraphs = const [],
    this.bullets = const [],
  });

  final String title;
  final List<String> paragraphs;
  final List<String> bullets;

  factory PrivacySection.fromJson(Map<String, dynamic> json) {
    return PrivacySection(
      title: (json['title'] as String?)?.trim().isNotEmpty == true
          ? json['title'] as String
          : '',
      paragraphs: _stringList(json['paragraphs']),
      bullets: _stringList(json['bullets']),
    );
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((item) => item?.toString().trim() ?? '')
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }
}

/// Политика конфиденциальности конкретного сервера.
/// Загружается с самого сервера, поэтому у каждого сервера она своя.
class PrivacyPolicy {
  const PrivacyPolicy({
    required this.title,
    required this.updated,
    required this.operator,
    required this.contact,
    required this.intro,
    required this.sections,
    this.url,
  });

  final String title;
  final String updated;
  final String operator;
  final String contact;
  final String intro;
  final List<PrivacySection> sections;
  final String? url;

  factory PrivacyPolicy.fromJson(Map<String, dynamic> json) {
    final rawSections = json['sections'];
    return PrivacyPolicy(
      title: (json['title'] as String?)?.trim().isNotEmpty == true
          ? json['title'] as String
          : 'Политика конфиденциальности',
      updated: (json['updated'] as String?)?.trim() ?? '',
      operator: (json['operator'] as String?)?.trim() ?? '',
      contact: (json['contact'] as String?)?.trim() ?? '',
      intro: (json['intro'] as String?)?.trim() ?? '',
      sections: rawSections is List
          ? rawSections
                .whereType<Map>()
                .map(
                  (item) =>
                      PrivacySection.fromJson(item.cast<String, dynamic>()),
                )
                .where((section) => section.title.isNotEmpty)
                .toList(growable: false)
          : const [],
      url: (json['url'] as String?)?.trim(),
    );
  }
}
