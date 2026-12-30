class BibTeXEntry {
  final String id;
  final String type;
  final Map<String, String> fields;

  const BibTeXEntry({
    required this.id,
    required this.type,
    required this.fields,
  });

  String get title => _cleanBraces(fields['title'] ?? '');
  String get author => _cleanBraces(fields['author'] ?? '');
  String get year => fields['year'] ?? '';
  String get citeCommand => '\\cite{$id}';

  String get displayString {
    final parts = <String>[];
    if (author.isNotEmpty) {
      final names = author.split(' and ');
      parts.add(names.length > 3 ? '${names.first} et al.' : author);
    }
    if (year.isNotEmpty) parts.add('($year)');
    final citation = parts.join(' ');
    if (title.isNotEmpty) return '$citation \u2014 $title';
    return citation.isEmpty ? id : '$citation: $id';
  }

  static String _cleanBraces(String input) {
    var result = input.trim();
    if (result.startsWith('{') && result.endsWith('}') && result.length >= 2) {
      result = result.substring(1, result.length - 1);
    }
    return result;
  }
}
