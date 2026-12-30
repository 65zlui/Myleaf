import '../models/bibtex_entry.dart';

class BibTeXParseException implements Exception {
  final String message;
  const BibTeXParseException(this.message);

  @override
  String toString() => 'BibTeXParseException: $message';
}

/// Pure-Dart port of `BibTeXParser.swift`:
/// - Allows `.`, `/`, `+` in citation keys (DBLP, arXiv, Zotero).
/// - Skips top-level `%` comments without stripping `%` lines inside field values.
class BibTeXParser {
  static List<BibTeXEntry> parse(String content) {
    final entries = <BibTeXEntry>[];
    final cursor = _Cursor(content);

    while (!cursor.isAtEnd) {
      _skipWhitespace(cursor);
      if (cursor.isAtEnd) break;

      if (cursor.peek() == '%') {
        _skipCommentLine(cursor);
        continue;
      }

      if (cursor.read() != '@') continue;

      final type = _scanWord(cursor)?.toLowerCase();
      if (type == null) continue;

      _skipWhitespace(cursor);
      final open = cursor.read();
      if (open != '{' && open != '(') continue;
      final close = open == '{' ? '}' : ')';

      if (type == 'string' || type == 'preamble' || type == 'comment') {
        _skipDelimited(cursor, open!, close);
        continue;
      }

      _skipWhitespace(cursor);
      final key = _scanCitationKey(cursor, close);
      if (key == null) {
        throw const BibTeXParseException('expected citation key');
      }

      _skipWhitespace(cursor);
      final sep = cursor.read();
      if (sep != ',') {
        if (sep == close) {
          entries.add(BibTeXEntry(id: key, type: type, fields: const {}));
          continue;
        }
        throw const BibTeXParseException("expected ',' after citation key");
      }

      final fields = _scanFields(cursor, close);
      entries.add(BibTeXEntry(id: key, type: type, fields: fields));
    }

    return entries;
  }

  static void _skipCommentLine(_Cursor cursor) {
    while (!cursor.isAtEnd) {
      final ch = cursor.read();
      if (ch == '\n' || ch == '\r') break;
    }
  }

  static void _skipDelimited(_Cursor cursor, String open, String close) {
    var depth = 1;
    while (!cursor.isAtEnd) {
      final ch = cursor.read();
      if (ch == r'\') {
        cursor.read();
      } else if (ch == open) {
        depth++;
      } else if (ch == close) {
        depth--;
        if (depth == 0) return;
      }
    }
  }

  static Map<String, String> _scanFields(_Cursor cursor, String close) {
    final fields = <String, String>{};
    while (!cursor.isAtEnd) {
      _skipWhitespace(cursor);
      if (cursor.isAtEnd) break;

      if (cursor.peek() == close) {
        cursor.read();
        return fields;
      }

      final fieldName = _scanWord(cursor);
      if (fieldName == null) {
        cursor.read();
        continue;
      }

      _skipWhitespace(cursor);
      if (cursor.read() != '=') continue;

      _skipWhitespace(cursor);
      final value = _scanFieldValue(cursor);
      fields[fieldName.toLowerCase()] = value;
    }
    throw const BibTeXParseException('unexpected end of entry');
  }

  static String _scanFieldValue(_Cursor cursor) {
    _skipWhitespace(cursor);
    final first = cursor.peek();
    if (first == null) {
      throw const BibTeXParseException('expected field value');
    }
    if (first == '{') return _scanBracedValue(cursor);
    if (first == '"') return _scanQuotedValue(cursor);
    return _scanWord(cursor) ?? '';
  }

  static String _scanBracedValue(_Cursor cursor) {
    cursor.read(); // '{'
    var depth = 1;
    final buffer = StringBuffer();
    while (!cursor.isAtEnd) {
      final ch = cursor.read()!;
      if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0) return buffer.toString().trim();
      }
      buffer.write(ch);
    }
    throw const BibTeXParseException('unterminated braced field');
  }

  static String _scanQuotedValue(_Cursor cursor) {
    cursor.read(); // '"'
    var braceDepth = 0;
    var escaped = false;
    final buffer = StringBuffer();
    while (!cursor.isAtEnd) {
      final ch = cursor.read()!;
      if (escaped) {
        buffer.write(ch);
        escaped = false;
        continue;
      }
      if (ch == r'\') {
        buffer.write(ch);
        escaped = true;
        continue;
      }
      if (ch == '{') {
        braceDepth++;
      } else if (ch == '}') {
        if (braceDepth > 0) braceDepth--;
      } else if (ch == '"' && braceDepth == 0) {
        return buffer.toString().trim();
      }
      buffer.write(ch);
    }
    return buffer.toString().trim();
  }

  static String? _scanCitationKey(_Cursor cursor, String close) {
    final buffer = StringBuffer();
    while (!cursor.isAtEnd) {
      final ch = cursor.peek()!;
      if (ch.trim().isEmpty || ch == ',' || ch == close) break;
      buffer.write(cursor.read());
    }
    return buffer.isEmpty ? null : buffer.toString();
  }

  static final RegExp _wordChar = RegExp(r'[A-Za-z0-9\-_:]');

  static String? _scanWord(_Cursor cursor) {
    final buffer = StringBuffer();
    while (!cursor.isAtEnd && _wordChar.hasMatch(cursor.peek()!)) {
      buffer.write(cursor.read());
    }
    return buffer.isEmpty ? null : buffer.toString();
  }

  static void _skipWhitespace(_Cursor cursor) {
    while (!cursor.isAtEnd && cursor.peek()!.trim().isEmpty) {
      cursor.read();
    }
  }
}

class _Cursor {
  final String text;
  int index = 0;

  _Cursor(this.text);

  bool get isAtEnd => index >= text.length;
  String? peek() => isAtEnd ? null : text[index];
  String? read() => isAtEnd ? null : text[index++];
}
