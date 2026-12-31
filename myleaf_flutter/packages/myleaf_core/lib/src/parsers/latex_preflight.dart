/// Result of running cross-platform LaTeX compatibility preflight checks
/// against a temporary compile copy (the user's original `.tex` file on disk
/// is never modified).
class LaTeXPreflightResult {
  final String source;
  final List<String> notes;

  const LaTeXPreflightResult({
    required this.source,
    this.notes = const [],
  });

  bool get didRewrite => notes.isNotEmpty;

  String formatLogHeader() {
    if (notes.isEmpty) return '';
    return notes.map((n) => '[myleaf preflight] $n').join('\n');
  }
}

/// Pure-Dart source normalizer shared across macOS, Windows, Linux, and Web
/// (remote compiler) so Overleaf/AI-generated `.tex` documents compile cleanly
/// on Tectonic/XeTeX without manual per-device edits.
class LaTeXPreflight {
  static final RegExp _babelUsePackage = RegExp(
    r'(\\usepackage\s*\[)([^\]]*)(\]\s*\{\s*babel\s*\})',
    multiLine: true,
    dotAll: true,
  );

  static final RegExp _bidiBasicOption = RegExp(
    r'\bbidi\s*=\s*basic\b',
  );

  static final RegExp _babelProvide = RegExp(
    r'(\\babelprovide\s*\[)([^\]]*)(\]\s*\{[^}]*\})',
    multiLine: true,
    dotAll: true,
  );

  static final RegExp _onCharOption = RegExp(
    r'\bonchar\s*=\s*(?:[^,\]]+)',
  );

  static final RegExp _luaOnlyPackages = RegExp(
    r'\\usepackage(?:\s*\[[^\]]*\])?\s*\{[^}]*\b(luacode|luatextra|lua-ul|luamplib)\b[^}]*\}',
  );

  static final RegExp _ifLuaTeXBlock = RegExp(
    r'\\ifLuaTeX\b.*?\\(?:else|fi)\b',
    dotAll: true,
  );

  static final RegExp _fontSpecCall = RegExp(
    r'(\\(?:babelfont|setmainfont|setsansfont|setmonofont|setCJKmainfont|setCJKsansfont|setCJKmonofont|newfontfamily|fontspec)\b(?:\s*\[[^\]]*\])?(?:\s*\{[^}]*\})?\s*\{)([^}\n]+)(\})',
    multiLine: true,
  );

  /// Common Overleaf/Linux -> macOS built-in font fallback mappings.
  static const Map<String, String> defaultMacOSFontFallbacks = {
    'Noto Sans': 'Helvetica Neue',
    'Noto Serif': 'Times New Roman',
    'Noto Sans Mono': 'Menlo',
    'Noto Sans CJK SC': 'PingFang SC',
    'Noto Serif CJK SC': 'Songti SC',
    'Noto Sans SC': 'PingFang SC',
    'Noto Serif SC': 'Songti SC',
    'Source Han Sans SC': 'PingFang SC',
    'Source Han Serif SC': 'Songti SC',
  };

  /// Common Overleaf/Linux -> Windows built-in font fallback mappings.
  static const Map<String, String> defaultWindowsFontFallbacks = {
    'Noto Sans': 'Arial',
    'Noto Serif': 'Times New Roman',
    'Noto Sans Mono': 'Consolas',
    'Noto Sans CJK SC': 'Microsoft YaHei',
    'Noto Serif CJK SC': 'SimSun',
    'Noto Sans SC': 'Microsoft YaHei',
    'Noto Serif SC': 'SimSun',
    'Source Han Sans SC': 'Microsoft YaHei',
    'Source Han Serif SC': 'SimSun',
  };

  /// Normalizes known XeTeX/Tectonic incompatibilities on a compile-time copy.
  static LaTeXPreflightResult prepareForTectonic(
    String source, {
    Map<String, String> fontFallbacks = const {},
  }) {
    if (source.isEmpty) {
      return LaTeXPreflightResult(source: source);
    }

    final notes = <String>[];
    var rewritten = source;

    // Track ranges explicitly guarded by `\ifLuaTeX ... \else/\fi` so we
    // never alter intentional dual-engine preambles.
    final guardedRanges = _ifLuaTeXBlock
        .allMatches(source)
        .map((m) => (m.start, m.end))
        .toList();

    bool isGuarded(int start, int end) {
      for (final (gStart, gEnd) in guardedRanges) {
        if (start >= gStart && end <= gEnd) return true;
      }
      return false;
    }

    bool isCommentedLine(String text, int offset) {
      final lineStart = text.lastIndexOf('\n', offset == 0 ? 0 : offset - 1) + 1;
      final prefix = text.substring(lineStart, offset);
      var escaped = false;
      for (var i = 0; i < prefix.length; i++) {
        final code = prefix.codeUnitAt(i);
        if (escaped) {
          escaped = false;
          continue;
        }
        if (code == 0x5C /* \ */) {
          escaped = true;
        } else if (code == 0x25 /* % */) {
          return true;
        }
      }
      return false;
    }

    var babelRewrites = 0;
    rewritten = rewritten.replaceAllMapped(_babelUsePackage, (match) {
      if (isGuarded(match.start, match.end)) return match.group(0)!;
      if (isCommentedLine(source, match.start)) return match.group(0)!;
      final opts = match.group(2)!;
      if (!_bidiBasicOption.hasMatch(opts)) return match.group(0)!;

      babelRewrites++;
      final nextOpts = opts.replaceAll(_bidiBasicOption, 'bidi=default');
      return '${match.group(1)}$nextOpts${match.group(3)}';
    });

    if (babelRewrites > 0) {
      notes.add(
        'Rewrote babel option bidi=basic -> bidi=default for Tectonic/XeTeX compatibility ($babelRewrites occurrence${babelRewrites == 1 ? '' : 's'}). Original file was not modified.',
      );
    }

    var onCharRewrites = 0;
    rewritten = rewritten.replaceAllMapped(_babelProvide, (match) {
      if (isGuarded(match.start, match.end)) return match.group(0)!;
      if (isCommentedLine(rewritten, match.start)) return match.group(0)!;
      final opts = match.group(2)!;
      if (!_onCharOption.hasMatch(opts)) return match.group(0)!;

      onCharRewrites++;
      final cleaned = opts
          .split(',')
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty && !_onCharOption.hasMatch(part))
          .join(', ');
      return '${match.group(1)}$cleaned${match.group(3)}';
    });

    if (onCharRewrites > 0) {
      notes.add(
        'Removed LuaLaTeX-only babelprovide option onchar=... for Tectonic/XeTeX compatibility ($onCharRewrites occurrence${onCharRewrites == 1 ? '' : 's'}). Original file was not modified.',
      );

      // Without LuaTeX's `onchar=ids fonts`, XeTeX renders CJK characters with
      // the Latin font (missing glyphs). Inject `xeCJK` so Chinese renders crisply.
      final hasCjkSupport = RegExp(
        r'\\usepackage(?:\[[^\]]*\])?\{[^}]*\b(?:xeCJK|ctex)\b[^}]*\}|\\documentclass(?:\[[^\]]*\])?\{[^}]*\bctex\w*\b[^}]*\}',
      ).hasMatch(rewritten);
      final hasCjkChars = RegExp(r'[\u4E00-\u9FFF]').hasMatch(rewritten);
      if (!hasCjkSupport && hasCjkChars) {
        final cjkFont = fontFallbacks['Noto Sans CJK SC'] ??
            fontFallbacks['Noto Serif CJK SC'] ??
            'PingFang SC';
        final beginDocIdx = rewritten.indexOf(r'\begin{document}');
        if (beginDocIdx >= 0) {
          final injection =
              '\\usepackage{xeCJK}\n\\setCJKmainfont{$cjkFont}\n\\setCJKsansfont{$cjkFont}\n';
          rewritten = rewritten.substring(0, beginDocIdx) +
              injection +
              rewritten.substring(beginDocIdx);
          notes.add(
            'Injected xeCJK with "$cjkFont" so CJK characters render in XeTeX/Tectonic after removing onchar=.... Original file was not modified.',
          );
        }
      }
    }

    if (fontFallbacks.isNotEmpty) {
      final mapped = <String, String>{};
      rewritten = rewritten.replaceAllMapped(_fontSpecCall, (match) {
        if (isCommentedLine(rewritten, match.start)) return match.group(0)!;
        final rawFont = match.group(2)!.trim();
        final replacement = fontFallbacks[rawFont];
        if (replacement == null || replacement == rawFont) {
          return match.group(0)!;
        }
        mapped[rawFont] = replacement;
        return '${match.group(1)}$replacement${match.group(3)}';
      });
      for (final entry in mapped.entries) {
        notes.add(
          'Mapped missing font "${entry.key}" -> "${entry.value}" for compatibility. Original file was not modified.',
        );
      }
    }

    for (final match in _luaOnlyPackages.allMatches(rewritten)) {
      if (isGuarded(match.start, match.end)) continue;
      if (isCommentedLine(rewritten, match.start)) continue;
      final pkg = match.group(1);
      if (pkg != null) {
        notes.add(
          'Warning: package "$pkg" requires LuaLaTeX and may fail on Tectonic/XeTeX.',
        );
      }
    }

    return LaTeXPreflightResult(source: rewritten, notes: notes);
  }
}
