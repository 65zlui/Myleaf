import 'dart:io';

import 'package:myleaf_core/myleaf_core.dart';
import 'package:test/test.dart';

void main() {
  group('LaTeXTokenizer', () {
    test('tokenizes environment keywords and commands', () {
      const source = r'\begin{document} \textbf{Hi} \end{document}';
      final result = LaTeXTokenizer.tokenize(source);
      final envKeywords = result.tokens
          .where((t) => t.type == LaTeXTokenType.environmentKeyword)
          .map((t) => source.substring(t.range.start, t.range.end))
          .toList();
      expect(envKeywords, [r'\begin', r'\end']);
    });

    test('captures math content and skips commands inside comments', () {
      const source = '\$x + 1\$ % \\textbf{ignored} \$notmath\$\n\\% \\emph{real}';
      final result = LaTeXTokenizer.tokenize(source);
      expect(
        result.mathContentRanges
            .map((r) => source.substring(r.start, r.end))
            .toList(),
        ['x + 1'],
      );
      final commands = result.tokens
          .where((t) => t.type == LaTeXTokenType.command)
          .map((t) => source.substring(t.range.start, t.range.end))
          .toList();
      expect(commands, contains(r'\emph'));
      expect(commands, isNot(contains(r'\textbf')));
    });
  });

  group('BibTeXParser', () {
    test('accepts slash/dot/plus keys and preserves % lines inside fields', () {
      const bib = '''
% Top-level comment
@inproceedings{DBLP:conf/chi/Smith+24.a,
  title = {Sample Title},
  abstract = {Line 1
% Percent line inside field
Line 3}
}''';
      final entries = BibTeXParser.parse(bib);
      expect(entries, hasLength(1));
      expect(entries.first.id, 'DBLP:conf/chi/Smith+24.a');
      expect(entries.first.fields['abstract'], contains('% Percent line inside field'));
    });
  });

  group('HoverLookupService', () {
    test('parses fenced JSON response', () {
      final parsed = HoverLookupService.parse('''
```json
{"translation": "译文", "role": "方法步骤"}
```''');
      expect(parsed.translation, '译文');
      expect(parsed.role, '方法步骤');
    });
  });

  group('DeepSeekApiBackend', () {
    test('normalizes base URL with chat/completions suffix', () {
      expect(
        DeepSeekApiBackend.normalizeEndpoint(Uri.parse('https://api.deepseek.com/v1'))
            .toString(),
        'https://api.deepseek.com/v1/chat/completions',
      );
      expect(
        DeepSeekApiBackend.normalizeEndpoint(
          Uri.parse('https://example.com/v1/chat/completions'),
        ).toString(),
        'https://example.com/v1/chat/completions',
      );
    });
  });

  group('LaTeXPreflight', () {
    test('rewrites babel bidi=basic to bidi=default for Tectonic', () {
      const source = r'''
\documentclass{article}
\usepackage[english, bidi=basic]{babel}
\begin{document}Hello\end{document}
''';
      final result = LaTeXPreflight.prepareForTectonic(source);
      expect(result.didRewrite, isTrue);
      expect(result.source, contains('bidi=default'));
      expect(result.source, isNot(contains('bidi=basic')));
      expect(result.formatLogHeader(), contains('bidi=basic -> bidi=default'));
    });

    test('preserves commented lines and \\ifLuaTeX guarded blocks', () {
      const source = r'''
% \usepackage[bidi=basic, english]{babel}
\ifLuaTeX
  \usepackage[bidi=basic, english]{babel}
\else
  \usepackage[bidi=default, english]{babel}
\fi
''';
      final result = LaTeXPreflight.prepareForTectonic(source);
      expect(result.didRewrite, isFalse);
      expect(result.source, source);
    });

    test('warns on LuaLaTeX-only packages outside comments', () {
      const source = r'\usepackage{luacode}';
      final result = LaTeXPreflight.prepareForTectonic(source);
      expect(result.notes.single, contains('luacode'));
    });

    test('strips LuaLaTeX-only onchar option from babelprovide', () {
      const source = r'\babelprovide[import, onchar=ids fonts]{english}';
      final result = LaTeXPreflight.prepareForTectonic(source);
      expect(result.didRewrite, isTrue);
      expect(result.source, r'\babelprovide[import]{english}');
      expect(result.formatLogHeader(), contains('onchar='));
    });

    test('injects xeCJK when onchar is removed on a CJK document', () {
      const source = r'''
\documentclass{article}
\babelprovide[import, onchar=ids fonts]{chinese}
\begin{document}
你好世界
\end{document}
''';
      final result = LaTeXPreflight.prepareForTectonic(
        source,
        fontFallbacks: LaTeXPreflight.defaultMacOSFontFallbacks,
      );
      expect(result.source, contains(r'\usepackage{xeCJK}'));
      expect(result.source, contains(r'\setCJKmainfont{PingFang SC}'));
    });

    test('maps missing Overleaf/Linux fonts via fontFallbacks outside comments', () {
      const source = r'''
% \babelfont{rm}{Noto Sans}
\babelfont{rm}{Noto Sans}
\babelfont[chinese]{rm}{Noto Serif CJK SC}
''';
      final result = LaTeXPreflight.prepareForTectonic(
        source,
        fontFallbacks: LaTeXPreflight.defaultMacOSFontFallbacks,
      );
      expect(result.didRewrite, isTrue);
      expect(result.source, contains(r'% \babelfont{rm}{Noto Sans}'));
      expect(result.source, contains(r'\babelfont{rm}{Helvetica Neue}'));
      expect(result.source, contains(r'\babelfont[chinese]{rm}{Songti SC}'));
      expect(result.formatLogHeader(), contains('Noto Sans'));
    });
  });

  group('TemplatePackCrypto', () {
    test('decrypts Swift-packed templates.mlpack with all 19 templates', () async {
      final packFile = File('../../apps/myleaf_app/assets/templates.mlpack');
      final bytes = await packFile.readAsBytes();
      final templates = await TemplatePackCrypto.decodeTemplates(bytes);

      expect(templates, hasLength(19));
      expect(templates.where((t) => t.category == TemplateCategory.conference), hasLength(8));
      expect(templates.where((t) => t.category == TemplateCategory.journal), hasLength(3));
      expect(templates.where((t) => t.category == TemplateCategory.thesis), hasLength(8));
    });
  });
}
