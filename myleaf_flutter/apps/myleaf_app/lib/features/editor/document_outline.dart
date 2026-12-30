/// A section/heading entry extracted from LaTeX source for quick navigation.
class OutlineItem {
  final int level; // 0 = chapter, 1 = section, 2 = subsection, 3 = subsubsection
  final String title;
  final int offset;
  final int lineNumber;

  const OutlineItem({
    required this.level,
    required this.title,
    required this.offset,
    required this.lineNumber,
  });
}

final RegExp _outlineDirective = RegExp(
  r'\\(chapter|section|subsection|subsubsection)\*?\s*(?:\[[^\]]*\])?\s*\{([^}\n]+)\}',
);

/// Extracts `\chapter`, `\section`, `\subsection`, and `\subsubsection`
/// entries outside `%` line comments.
List<OutlineItem> parseLatexOutline(String source) {
  if (source.isEmpty) return const [];
  final items = <OutlineItem>[];

  var lineStart = 0;
  var lineNumber = 1;
  while (lineStart <= source.length) {
    final newline = source.indexOf('\n', lineStart);
    final lineEnd = newline < 0 ? source.length : newline;
    final line = source.substring(lineStart, lineEnd);

    // Trim inline `%` comment respecting escaped `\%`.
    final commentIndex = _firstUnescapedPercent(line);
    final active = commentIndex >= 0 ? line.substring(0, commentIndex) : line;

    final match = _outlineDirective.firstMatch(active);
    if (match != null) {
      final command = match.group(1)!;
      final rawTitle = match.group(2)!.trim();
      if (rawTitle.isNotEmpty) {
        items.add(OutlineItem(
          level: _levelForCommand(command),
          title: rawTitle,
          offset: lineStart + match.start,
          lineNumber: lineNumber,
        ));
      }
    }

    if (newline < 0) break;
    lineStart = newline + 1;
    lineNumber++;
  }

  return items;
}

int _levelForCommand(String command) {
  switch (command) {
    case 'chapter':
      return 0;
    case 'section':
      return 1;
    case 'subsection':
      return 2;
    case 'subsubsection':
      return 3;
    default:
      return 1;
  }
}

int _firstUnescapedPercent(String line) {
  var escaped = false;
  for (var i = 0; i < line.length; i++) {
    final code = line.codeUnitAt(i);
    if (escaped) {
      escaped = false;
      continue;
    }
    if (code == 0x5C /* \ */) {
      escaped = true;
    } else if (code == 0x25 /* % */) {
      return i;
    }
  }
  return -1;
}

final RegExp _cjkChar = RegExp(r'[\u4E00-\u9FFF\u3400-\u4DBF\u3040-\u30FF\uAC00-\uD7AF]');
final RegExp _latexCommand = RegExp(r'\\[A-Za-z@]+\*?(?:\[[^\]]*\])?');
final RegExp _latinWord = RegExp(r"[A-Za-z0-9]+(?:['’-][A-Za-z0-9]+)*");

/// Estimates academic word count (English/numeric words + CJK characters),
/// skipping `%` comments and LaTeX control sequence names.
int countLatexWords(String source) {
  if (source.isEmpty) return 0;
  final stripped = StringBuffer();
  var lineStart = 0;
  while (lineStart <= source.length) {
    final newline = source.indexOf('\n', lineStart);
    final lineEnd = newline < 0 ? source.length : newline;
    final line = source.substring(lineStart, lineEnd);
    final commentIndex = _firstUnescapedPercent(line);
    stripped.writeln(commentIndex >= 0 ? line.substring(0, commentIndex) : line);
    if (newline < 0) break;
    lineStart = newline + 1;
  }

  final withoutCommands = stripped.toString().replaceAll(_latexCommand, ' ');
  final cjkCount = _cjkChar.allMatches(withoutCommands).length;
  final latinCount = _latinWord.allMatches(withoutCommands).length;
  return cjkCount + latinCount;
}
