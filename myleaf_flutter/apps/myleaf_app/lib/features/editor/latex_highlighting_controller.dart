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

    // Build per-code-unit style overrides via sorted change points.
    final boundaries = <int>{0, source.length};
    for (final token in result.tokens) {
      if (token.range.start >= 0 && token.range.end <= source.length) {
        boundaries.add(token.range.start);
        boundaries.add(token.range.end);
      }
    }
    for (final range in result.mathContentRanges) {
      if (range.start >= 0 && range.end <= source.length) {
        boundaries.add(range.start);
        boundaries.add(range.end);
      }
    }
    for (final range in result.commentRanges) {
      if (range.start >= 0 && range.end <= source.length) {
        boundaries.add(range.start);
        boundaries.add(range.end);
      }
    }
    for (final m in matches) {
      boundaries.add(m.start);
      boundaries.add(m.end);
    }

    final sorted = boundaries.toList()..sort();
    final spans = <InlineSpan>[];

    // Layer lookup pointers (each list is relatively small for typical documents).
    for (var i = 0; i < sorted.length - 1; i++) {
      final start = sorted[i];
      final end = sorted[i + 1];
      if (end <= start) continue;

      Color color = syntaxTheme.text;
      FontWeight weight = baseStyle.fontWeight ?? FontWeight.normal;
      Color? bgColor;

      // 1. Ordinary token
      for (final token in result.tokens) {
        if (token.range.start <= start && token.range.end >= end) {
          color = syntaxTheme.colorFor(token.type);
          if (token.bold) weight = FontWeight.w600;
          break;
        }
      }

      // 2. Math content overrides ordinary tokens
      for (final math in result.mathContentRanges) {
        if (math.start <= start && math.end >= end) {
          color = syntaxTheme.mathContent;
          weight = FontWeight.normal;
          break;
        }
      }

      // 3. Comments always win
      for (final comment in result.commentRanges) {
        if (comment.start <= start && comment.end >= end) {
          color = syntaxTheme.comment;
          weight = FontWeight.normal;
          break;
        }
      }

      // 4. Search match highlight overlay
      for (var mIdx = 0; mIdx < matches.length; mIdx++) {
        final m = matches[mIdx];
        if (m.start <= start && m.end >= end) {
          bgColor = mIdx == activeMatchIndex
              ? const Color(0xFFFFB300).withValues(alpha: 0.55)
              : syntaxTheme.searchHighlight;
          break;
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
