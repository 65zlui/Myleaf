enum TemplateCategory {
  conference('Conference'),
  journal('Journal'),
  thesis('Thesis');

  final String displayName;
  const TemplateCategory(this.displayName);

  static TemplateCategory? fromRawValue(String raw) {
    for (final value in TemplateCategory.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

class Template {
  final String id;
  final String name;
  final String subtitle;
  final TemplateCategory category;
  final String content;

  const Template({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.category,
    required this.content,
  });

  factory Template.fromJson(Map<String, dynamic> json) {
    final category = TemplateCategory.fromRawValue(json['category'] as String? ?? '');
    if (category == null) {
      throw FormatException('Unknown template category: ${json['category']}');
    }
    return Template(
      id: json['id'] as String,
      name: json['name'] as String,
      subtitle: json['subtitle'] as String? ?? '',
      category: category,
      content: json['content'] as String,
    );
  }
}
