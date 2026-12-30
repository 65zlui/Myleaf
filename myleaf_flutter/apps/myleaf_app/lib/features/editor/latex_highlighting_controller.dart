import 'package:flutter/material.dart';
import 'package:myleaf_core/myleaf_core.dart';

/// Color palette matching myleaf's native macOS `LaTeXSyntaxHighlighter`.
class LaTeXSyntaxTheme {
  final Color comment;
  final Color command;
  final Color environmentKeyword;
  final Color argumentBrace;
  final Color optionalBrace;
  final Color mathDelimiter;
  final Color mathContent;
  final Color text;
  final Color background;
  final Color gutterBackground;
  final Color gutterText;
  final Color chromeBackground;
  final Color border;
  final Color searchHighlight;

  const LaTeXSyntaxTheme({
    required this.comment,
    required this.command,
    required this.environmentKeyword,
    required this.argumentBrace,
    required this.optionalBrace,
    required this.mathDelimiter,
    required this.mathContent,
    required this.text,
    required this.background,
    required this.gutterBackground,
    required this.gutterText,
    required this.chromeBackground,
    required this.border,
    required this.searchHighlight,
  });

  static const LaTeXSyntaxTheme light = LaTeXSyntaxTheme(
    comment: Color(0xFF008000),
    command: Color(0xFF0000FF),
    environmentKeyword: Color(0xFFAF00DB),
    argumentBrace: Color(0xFFA31515),
    optionalBrace: Color(0xFFA31515),
    mathDelimiter: Color(0xFFCD3131),
    mathContent: Color(0xFFCD3131),
    text: Color(0xFF1E1E1E),
    background: Color(0xFFFFFFFF),
    gutterBackground: Color(0xFFF7F7F8),
    gutterText: Color(0xFF8C8C94),
    chromeBackground: Color(0xFFF2F2F4),
    border: Color(0xFFE0E0E4),
    searchHighlight: Color(0x66FFD54F),
  );

  static const LaTeXSyntaxTheme dark = LaTeXSyntaxTheme(
    comment: Color(0xFF6A9955),
    command: Color(0xFF569CD6),
    environmentKeyword: Color(0xFFC586C0),
    argumentBrace: Color(0xFFD4D4D4),
    optionalBrace: Color(0xFFD4D4D4),
    mathDelimiter: Color(0xFFCE9178),
    mathContent: Color(0xFFCE9178),
    text: Color(0xFFE6E6E6),
    background: Color(0xFF1E1E1E),
    gutterBackground: Color(0xFF252526),
    gutterText: Color(0xFF707078),
    chromeBackground: Color(0xFF2B2B2D),
    border: Color(0xFF3A3A3D),
    searchHighlight: Color(0x88613214),
  );

  Color colorFor(LaTeXTokenType type) {
    switch (type) {
      case LaTeXTokenType.comment:
        return comment;
      case LaTeXTokenType.command:
        return command;
      case LaTeXTokenType.environmentKeyword:
        return environmentKeyword;
      case LaTeXTokenType.argumentBrace:
        return argumentBrace;
      case LaTeXTokenType.optionalBrace:
        return optionalBrace;
      case LaTeXTokenType.mathDelimiter:
        return mathDelimiter;
      case LaTeXTokenType.mathContent:
        return mathContent;
      case LaTeXTokenType.text:
        return text;
    }
  }
}

/// `TextEditingController` backed by `myleaf_core`'s pure-Dart `LaTeXTokenizer`.
///
/// Key details:
/// - Skips custom span rewriting while an IME composition (e.g. Chinese Pinyin)
///   is active so preedit text is never dropped or duplicated.
/// - Flattens token, math, and comment layers in strict priority order:
///   comment > mathContent > ordinary token > plain text.
/// - Supports optional live search match highlighting.
class LaTeXHighlightingController extends TextEditingController {
  LaTeXSyntaxTheme syntaxTheme;
  String searchQuery = '';
  bool searchCaseSensitive = false;
  int activeMatchIndex = -1;

  String? _cachedSource;
  LaTeXSyntaxTheme? _cachedTheme;
  TextStyle? _cachedBaseStyle;
  String? _cachedSearchQuery;
  bool? _cachedCaseSensitive;
  int? _cachedActiveMatch;
  TextSpan? _cachedSpan;

  LaTeXHighlightingController({
    super.text,
    this.syntaxTheme = LaTeXSyntaxTheme.light,
  });

  /// Toggles `% ` line comments on the current line or selected line range.
  void toggleLineComments() {
    final source = text;
    if (!selection.isValid) return;

    final selStart = selection.start.clamp(0, source.length);
    final selEnd = selection.end.clamp(0, source.length);

    final blockStart =
        selStart == 0 ? 0 : source.lastIndexOf('\n', selStart - 1) + 1;
    var effectiveEnd = selEnd;
    if (effectiveEnd > blockStart && source[effectiveEnd - 1] == '\n') {
      effectiveEnd -= 1;
    }
    final nextNewline = source.indexOf('\n', effectiveEnd);
    final blockEnd = nextNewline < 0 ? source.length : nextNewline;

    final block = source.substring(blockStart, blockEnd);
    final lines = block.split('\n');
    final nonEmpty = lines.where((l) => l.trim().isNotEmpty);
    final shouldUncomment = nonEmpty.isNotEmpty &&
        nonEmpty.every((l) => l.trimLeft().startsWith('%'));

    final updatedLines = lines.map((line) {
      if (line.trim().isEmpty) return line;
      if (shouldUncomment) {
        final leadingLen = line.length - line.trimLeft().length;
        final leading = line.substring(0, leadingLen);
        final rest = line.substring(leadingLen);
        if (rest.startsWith('% ')) {
          return '$leading${rest.substring(2)}';
        }
        if (rest.startsWith('%')) {
          return '$leading${rest.substring(1)}';
        }
        return line;
      }
      return '% $line';
    }).join('\n');

    final newText =
        source.substring(0, blockStart) + updatedLines + source.substring(blockEnd);
    _invalidateCache();
    value = TextEditingValue(
      text: newText,
      selection: TextSelection(
        baseOffset: blockStart,
        extentOffset: blockStart + updatedLines.length,
      ),
    );
  }

  void _invalidateCache() {
    _cachedSpan = null;
  }

  void updateTheme(LaTeXSyntaxTheme newTheme) {
    if (identical(syntaxTheme, newTheme)) return;
    syntaxTheme = newTheme;
    _invalidateCache();
    notifyListeners();
  }

  void updateSearch({
    required String query,
    required bool caseSensitive,
    required int activeIndex,
  }) {
    if (searchQuery == query &&
        searchCaseSensitive == caseSensitive &&
        activeMatchIndex == activeIndex) {
      return;
    }
    searchQuery = query;
    searchCaseSensitive = caseSensitive;
    activeMatchIndex = activeIndex;
    _invalidateCache();
    notifyListeners();
  }

  List<TextRange> findMatches() {
    if (searchQuery.isEmpty) return const [];
    final haystack = searchCaseSensitive ? text : text.toLowerCase();
    final needle = searchCaseSensitive ? searchQuery : searchQuery.toLowerCase();
    final matches = <TextRange>[];
    var offset = 0;
    while (offset <= haystack.length - needle.length) {
      final index = haystack.indexOf(needle, offset);
      if (index < 0) break;
      matches.add(TextRange(start: index, end: index + needle.length));
      offset = index + needle.length;
    }
    return matches;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final baseStyle = (style ?? const TextStyle()).copyWith(
      color: syntaxTheme.text,
    );

    // Never interfere with active IME composing text (e.g. Pinyin).
    if (withComposing && value.composing.isValid && !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: baseStyle,
        withComposing: true,
      );
    }

    final source = text;
    if (source.isEmpty) {
      return TextSpan(text: '', style: baseStyle);
    }

    if (_cachedSpan != null &&
        _cachedSource == source &&
        identical(_cachedTheme, syntaxTheme) &&
        _cachedBaseStyle == baseStyle &&
        _cachedSearchQuery == searchQuery &&
        _cachedCaseSensitive == searchCaseSensitive &&
        _cachedActiveMatch == activeMatchIndex) {
      return _cachedSpan!;
    }

    final result = LaTeXTokenizer.tokenize(source);
    final matches = findMatches();

    final tokens = result.tokens
        .where((t) => t.range.start >= 0 && t.range.end <= source.length && t.range.end > t.range.start)
        .toList()
      ..sort((a, b) => a.range.start.compareTo(b.range.start));
    final mathRanges = result.mathContentRanges
        .where((r) => r.start >= 0 && r.end <= source.length && r.end > r.start)
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final commentRanges = result.commentRanges
        .where((r) => r.start >= 0 && r.end <= source.length && r.end > r.start)
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    // Build per-code-unit style overrides via sorted change points.
    final boundaries = <int>{0, source.length};
    for (final token in tokens) {
      boundaries.add(token.range.start);
      boundaries.add(token.range.end);
    }
    for (final range in mathRanges) {
      boundaries.add(range.start);
      boundaries.add(range.end);
    }
    for (final range in commentRanges) {
      boundaries.add(range.start);
      boundaries.add(range.end);
    }
    for (final m in matches) {
      boundaries.add(m.start);
      boundaries.add(m.end);
    }

    final sorted = boundaries.toList()..sort();
    final spans = <InlineSpan>[];

    // Linear two-pointer sweep across sorted intervals (O(N log N) total).
    var tIdx = 0;
    var mIdx = 0;
    var cIdx = 0;
    var sIdx = 0;

    for (var i = 0; i < sorted.length - 1; i++) {
      final start = sorted[i];
      final end = sorted[i + 1];
      if (end <= start) continue;

      while (tIdx < tokens.length && tokens[tIdx].range.end <= start) {
        tIdx++;
      }
      while (mIdx < mathRanges.length && mathRanges[mIdx].end <= start) {
        mIdx++;
      }
      while (cIdx < commentRanges.length && commentRanges[cIdx].end <= start) {
        cIdx++;
      }
      while (sIdx < matches.length && matches[sIdx].end <= start) {
        sIdx++;
      }

      Color color = syntaxTheme.text;
      FontWeight weight = baseStyle.fontWeight ?? FontWeight.normal;
      Color? bgColor;

      // 1. Ordinary token
      if (tIdx < tokens.length) {
        final token = tokens[tIdx];
        if (token.range.start <= start && token.range.end >= end) {
          color = syntaxTheme.colorFor(token.type);
          if (token.bold) weight = FontWeight.w600;
        }
      }

      // 2. Math content overrides ordinary tokens
      if (mIdx < mathRanges.length) {
        final math = mathRanges[mIdx];
        if (math.start <= start && math.end >= end) {
          color = syntaxTheme.mathContent;
          weight = FontWeight.normal;
        }
      }

      // 3. Comments always win
      if (cIdx < commentRanges.length) {
        final comment = commentRanges[cIdx];
        if (comment.start <= start && comment.end >= end) {
          color = syntaxTheme.comment;
          weight = FontWeight.normal;
        }
      }

      // 4. Search match highlight overlay
      if (sIdx < matches.length) {
        final m = matches[sIdx];
        if (m.start <= start && m.end >= end) {
          bgColor = sIdx == activeMatchIndex
              ? const Color(0xFFFFB300).withValues(alpha: 0.55)
              : syntaxTheme.searchHighlight;
        }
      }

      spans.add(TextSpan(
        text: source.substring(start, end),
        style: baseStyle.copyWith(
          color: color,
          fontWeight: weight,
          backgroundColor: bgColor,
        ),
      ));
    }

    final built = TextSpan(style: baseStyle, children: spans);
    _cachedSource = source;
    _cachedTheme = syntaxTheme;
    _cachedBaseStyle = baseStyle;
    _cachedSearchQuery = searchQuery;
    _cachedCaseSensitive = searchCaseSensitive;
    _cachedActiveMatch = activeMatchIndex;
    _cachedSpan = built;
    return built;
  }
}
