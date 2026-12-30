enum LaTeXTokenType {
  comment,
  command,
  environmentKeyword,
  argumentBrace,
  optionalBrace,
  mathDelimiter,
  mathContent,
  text,
}

class TextSpanRange {
  final int start;
  final int end;

  const TextSpanRange(this.start, this.end);

  int get length => end - start;

  bool intersects(TextSpanRange other) => start < other.end && other.start < end;

  @override
  bool operator ==(Object other) =>
      other is TextSpanRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

class LaTeXToken {
  final TextSpanRange range;
  final LaTeXTokenType type;
  final bool bold;

  const LaTeXToken({
    required this.range,
    required this.type,
    required this.bold,
  });
}

class LaTeXTokenizationResult {
  final List<LaTeXToken> tokens;
  final List<TextSpanRange> mathContentRanges;
  final List<TextSpanRange> commentRanges;

  const LaTeXTokenizationResult({
    required this.tokens,
    required this.mathContentRanges,
    required this.commentRanges,
  });
}

class _Rule {
  final RegExp regex;
  final LaTeXTokenType type;
  final int priority;
  final bool bold;

  const _Rule(this.regex, this.type, this.priority, this.bold);
}

/// Pure-Dart port of `LaTeXTokenizer.swift` preserving identical rule priorities,
/// escaped-percent comment handling, and math overlays.
class LaTeXTokenizer {
  static final List<_Rule> _rules = [
    _Rule(RegExp(r'\\(?:begin|end)\b'), LaTeXTokenType.environmentKeyword, 0, true),
    _Rule(RegExp(r'\\\[|\\\]|\\\(|\\\)|\$\$?'), LaTeXTokenType.mathDelimiter, 1, false),
    _Rule(RegExp(r'\\[a-zA-Z]+\*?'), LaTeXTokenType.command, 2, true),
    _Rule(RegExp(r'\\[^a-zA-Z]'), LaTeXTokenType.command, 3, true),
    _Rule(RegExp(r'\{'), LaTeXTokenType.argumentBrace, 4, false),
    _Rule(RegExp(r'\}'), LaTeXTokenType.argumentBrace, 4, false),
    _Rule(RegExp(r'\['), LaTeXTokenType.optionalBrace, 4, false),
    _Rule(RegExp(r'\]'), LaTeXTokenType.optionalBrace, 4, false),
  ];

  static final RegExp _commentRegex = RegExp(r'(?<!\\)(?:\\\\)*(%.*)');

  static final List<RegExp> _mathPatterns = [
    RegExp(r'(?<!\$)\$\$(?!\$)(.+?)(?<!\$)\$\$(?!\$)', dotAll: true),
    RegExp(r'(?<!\$)\$(?!\$)(.+?)(?<!\$)\$(?!\$)', dotAll: true),
    RegExp(r'\\\[(.+?)\\\]', dotAll: true),
    RegExp(r'\\\((.+?)\\\)', dotAll: true),
  ];

  static LaTeXTokenizationResult tokenize(String source) {
    final commentRanges = <TextSpanRange>[];
    for (final match in _commentRegex.allMatches(source)) {
      final group = match.group(1);
      if (group == null) continue;
      final start = match.end - group.length;
      commentRanges.add(TextSpanRange(start, match.end));
    }

    final candidates = <_Candidate>[];
    for (final rule in _rules) {
      for (final match in rule.regex.allMatches(source)) {
        final range = TextSpanRange(match.start, match.end);
        if (_intersectsAny(range, commentRanges)) continue;
        candidates.add(_Candidate(range, rule.type, rule.priority, rule.bold));
      }
    }

    candidates.sort((a, b) {
      if (a.range.start != b.range.start) {
        return a.range.start.compareTo(b.range.start);
      }
      return a.priority.compareTo(b.priority);
    });

    final tokens = <LaTeXToken>[];
    var lastEnd = 0;
    for (final candidate in candidates) {
      if (candidate.range.start < lastEnd) continue;
      tokens.add(LaTeXToken(
        range: candidate.range,
        type: candidate.type,
        bold: candidate.bold,
      ));
      if (candidate.range.end > lastEnd) lastEnd = candidate.range.end;
    }

    final mathContentRanges = <TextSpanRange>[];
    for (final regex in _mathPatterns) {
      for (final match in regex.allMatches(source)) {
        final group = match.group(1);
        if (group == null) continue;
        final full = match.group(0)!;
        final innerOffset = full.indexOf(group);
        if (innerOffset < 0) continue;
        final range = TextSpanRange(
          match.start + innerOffset,
          match.start + innerOffset + group.length,
        );
        if (_intersectsAny(range, commentRanges)) continue;
        mathContentRanges.add(range);
      }
    }

    return LaTeXTokenizationResult(
      tokens: tokens,
      mathContentRanges: mathContentRanges,
      commentRanges: commentRanges,
    );
  }

  static bool _intersectsAny(TextSpanRange range, List<TextSpanRange> ranges) {
    for (final other in ranges) {
      if (range.intersects(other)) return true;
    }
    return false;
  }
}

class _Candidate {
  final TextSpanRange range;
  final LaTeXTokenType type;
  final int priority;
  final bool bold;

  const _Candidate(this.range, this.type, this.priority, this.bold);
}
