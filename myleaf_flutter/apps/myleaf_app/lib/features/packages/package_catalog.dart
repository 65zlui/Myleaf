/// Metadata for a LaTeX package in the built-in catalog.
class LaTeXPackageInfo {
  final String name;
  final String category;
  final String description;

  const LaTeXPackageInfo({
    required this.name,
    required this.category,
    required this.description,
  });
}

/// Curated catalog of common academic LaTeX packages for search & pre-warming.
const List<LaTeXPackageInfo> kCommonLaTeXPackages = [
  LaTeXPackageInfo(name: 'amsmath', category: 'Math', description: 'AMS mathematical environments and equations'),
  LaTeXPackageInfo(name: 'amssymb', category: 'Math', description: 'AMS extended mathematical symbols'),
  LaTeXPackageInfo(name: 'amsthm', category: 'Math', description: 'Theorem, lemma, and proof environments'),
  LaTeXPackageInfo(name: 'mathtools', category: 'Math', description: 'Extensions and fixes for amsmath'),
  LaTeXPackageInfo(name: 'siunitx', category: 'Math', description: 'Consistent SI units and numbers formatting'),
  LaTeXPackageInfo(name: 'bm', category: 'Math', description: 'Bold math symbols'),
  LaTeXPackageInfo(name: 'physics', category: 'Math', description: 'Shortcuts for derivatives, bra-ket, and matrices'),
  LaTeXPackageInfo(name: 'graphicx', category: 'Figures', description: 'Include images and scale/rotate boxes'),
  LaTeXPackageInfo(name: 'subcaption', category: 'Figures', description: 'Sub-figures and sub-tables with captions'),
  LaTeXPackageInfo(name: 'float', category: 'Figures', description: 'Improved float placement control ([H])'),
  LaTeXPackageInfo(name: 'tikz', category: 'Graphics', description: 'Vector diagrams and programmable graphics'),
  LaTeXPackageInfo(name: 'pgfplots', category: 'Graphics', description: 'High-quality 2D/3D plots in LaTeX'),
  LaTeXPackageInfo(name: 'tcolorbox', category: 'Graphics', description: 'Styled colored boxes and callouts'),
  LaTeXPackageInfo(name: 'booktabs', category: 'Tables', description: 'Publication-quality table rules'),
  LaTeXPackageInfo(name: 'multirow', category: 'Tables', description: 'Cells spanning multiple table rows'),
  LaTeXPackageInfo(name: 'array', category: 'Tables', description: 'Extended column formatting for arrays/tables'),
  LaTeXPackageInfo(name: 'tabularx', category: 'Tables', description: 'Auto-width table columns'),
  LaTeXPackageInfo(name: 'longtable', category: 'Tables', description: 'Multi-page tables'),
  LaTeXPackageInfo(name: 'algorithm2e', category: 'Code', description: 'Typesetting pseudocode algorithms'),
  LaTeXPackageInfo(name: 'algpseudocode', category: 'Code', description: 'Algorithmicx pseudocode layout'),
  LaTeXPackageInfo(name: 'listings', category: 'Code', description: 'Syntax-highlighted source code blocks'),
  LaTeXPackageInfo(name: 'geometry', category: 'Layout', description: 'Page size and margin configuration'),
  LaTeXPackageInfo(name: 'fancyhdr', category: 'Layout', description: 'Custom headers and footers'),
  LaTeXPackageInfo(name: 'enumitem', category: 'Layout', description: 'Customize itemize and enumerate lists'),
  LaTeXPackageInfo(name: 'setspace', category: 'Layout', description: 'Line spacing control'),
  LaTeXPackageInfo(name: 'multicol', category: 'Layout', description: 'Multi-column text sections'),
  LaTeXPackageInfo(name: 'xcolor', category: 'Layout', description: 'Named and custom color support'),
  LaTeXPackageInfo(name: 'hyperref', category: 'Refs', description: 'Clickable links, bookmarks, and PDF metadata'),
  LaTeXPackageInfo(name: 'cleveref', category: 'Refs', description: 'Automatic cross-reference labels (Fig., Sec.)'),
  LaTeXPackageInfo(name: 'url', category: 'Refs', description: 'Clean line-breaking for URLs'),
  LaTeXPackageInfo(name: 'natbib', category: 'Refs', description: 'Author-year and numeric citations'),
  LaTeXPackageInfo(name: 'biblatex', category: 'Refs', description: 'Modern BibTeX/Biber bibliography system'),
  LaTeXPackageInfo(name: 'ctex', category: 'CJK', description: 'Chinese typesetting support for XeLaTeX'),
  LaTeXPackageInfo(name: 'xeCJK', category: 'CJK', description: 'CJK font handling in XeTeX/Tectonic'),
  LaTeXPackageInfo(name: 'fontspec', category: 'CJK', description: 'System OpenType/TrueType font selection'),
  LaTeXPackageInfo(name: 'microtype', category: 'Layout', description: 'Subtle typographic spacing improvements'),
];

final RegExp _usePackageDirective = RegExp(
  r'\\usepackage\s*(?:\[[^\]]*\])?\s*\{([^}]+)\}',
  dotAll: true,
);

/// Extracts all package names declared via `\usepackage{...}` outside `%` comments.
Set<String> parseUsedPackages(String source) {
  if (source.isEmpty) return const {};
  final stripped = StringBuffer();
  var lineStart = 0;
  while (lineStart <= source.length) {
    final newline = source.indexOf('\n', lineStart);
    final lineEnd = newline < 0 ? source.length : newline;
    final line = source.substring(lineStart, lineEnd);
    final commentIdx = _firstUnescapedPercent(line);
    stripped.writeln(commentIdx >= 0 ? line.substring(0, commentIdx) : line);
    if (newline < 0) break;
    lineStart = newline + 1;
  }

  final packages = <String>{};
  for (final match in _usePackageDirective.allMatches(stripped.toString())) {
    final rawList = match.group(1) ?? '';
    for (final part in rawList.split(',')) {
      final name = part.trim();
      if (name.isNotEmpty) packages.add(name);
    }
  }
  return packages;
}

/// Inserts `\usepackage{<packageName>}` cleanly into the preamble if missing.
/// Returns `null` if the package is already present.
String? insertUsePackageDirective(String source, String packageName) {
  final clean = packageName.trim();
  if (clean.isEmpty) return null;
  if (parseUsedPackages(source).contains(clean)) return null;

  final directive = '\\usepackage{$clean}\n';
  const beginDoc = r'\begin{document}';
  final beginIdx = source.indexOf(beginDoc);
  if (beginIdx >= 0) {
    final prefix = source.substring(0, beginIdx);
    final suffix = source.substring(beginIdx);
    final needsNewline = prefix.isNotEmpty && !prefix.endsWith('\n');
    return '$prefix${needsNewline ? '\n' : ''}$directive$suffix';
  }

  final docClassMatch = RegExp(
    r'\\documentclass\s*(?:\[[^\]]*\])?\s*\{[^}]+\}\s*\n?',
  ).firstMatch(source);
  if (docClassMatch != null) {
    final insertAt = docClassMatch.end;
    final prefix = source.substring(0, insertAt);
    final suffix = source.substring(insertAt);
    final needsNewline = prefix.isNotEmpty && !prefix.endsWith('\n');
    return '$prefix${needsNewline ? '\n' : ''}$directive$suffix';
  }

  return '$directive$source';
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
