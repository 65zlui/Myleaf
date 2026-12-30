import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'document_outline.dart';
import 'latex_highlighting_controller.dart';

const String kEditorPocSampleTex = r'''\documentclass{ctexart}
\usepackage{amsmath, amssymb}

\title{myleaf 跨端 LaTeX 编辑器高亮 POC}
\author{Zhang Rui}
\date{\today}

\begin{document}
\maketitle

% 这是顶层注释：其中的 \textbf{命令} 和 $x+1$ 不应被着色
\section{简介 (Introduction)}
这是一个基于纯 Dart \texttt{LaTeXTokenizer} 的实时语法高亮原型，支持浅色/深色主题切换与中文输入法。

转义百分号示例：准确率提升了 12.5\%，后面紧接的 \emph{斜体命令} 仍然正常高亮。
\\% 双反斜杠后的百分号开始注释 \textbf{此处为注释}

\section{数学公式示例}
行内公式：$E = mc^2$ 与 $\sum_{i=1}^{n} x_i$。

行间公式：
$$
\mathcal{L}(\theta) = \frac{1}{N} \sum_{i=1}^{N} \bigl( y_i - f_\theta(x_i) \bigr)^2
$$

\begin{equation*}
  P(A \mid B) = \frac{P(B \mid A) P(A)}{P(B)}
\end{equation*}

\end{document}
''';

class LaTeXEditorPane extends StatefulWidget {
  final String fileName;
  final String initialText;
  final int documentVersion;
  final bool isDark;
  final VoidCallback? onToggleTheme;
  final ValueChanged<String>? onChanged;

  const LaTeXEditorPane({
    super.key,
    this.fileName = 'paper.tex',
    this.initialText = kEditorPocSampleTex,
    this.documentVersion = 0,
    this.isDark = false,
    this.onToggleTheme,
    this.onChanged,
  });

  @override
  State<LaTeXEditorPane> createState() => _LaTeXEditorPaneState();
}

class _LaTeXEditorPaneState extends State<LaTeXEditorPane> {
  late final LaTeXHighlightingController _controller;
  late final ScrollController _editorScroll;
  late final ScrollController _gutterScroll;
  late final TextEditingController _findController;
  late final FocusNode _findFocusNode;
  late final FocusNode _editorFocusNode;

  double _fontSize = 13.5;
  bool _showFindBar = false;
  bool _showOutline = false;
  bool _caseSensitive = false;
  int _activeMatch = 0;
  List<TextRange> _matches = const [];
  List<OutlineItem> _outline = const [];
  String _savedText = '';
  int _cursorLine = 1;
  int _cursorCol = 1;
  int _lineCount = 1;
  int _wordCount = 0;

  LaTeXSyntaxTheme get _syntaxTheme =>
      widget.isDark ? LaTeXSyntaxTheme.dark : LaTeXSyntaxTheme.light;

  bool get _isDirty => _controller.text != _savedText;

  @override
  void initState() {
    super.initState();
    _savedText = widget.initialText;
    _controller = LaTeXHighlightingController(
      text: widget.initialText,
      syntaxTheme: _syntaxTheme,
    );
    _editorScroll = ScrollController();
    _gutterScroll = ScrollController();
    _findController = TextEditingController();
    _findFocusNode = FocusNode();
    _editorFocusNode = FocusNode();

    _controller.addListener(_onEditorChanged);
    _editorScroll.addListener(_syncGutterScroll);
    _updateCursorMetrics();
  }

  @override
  void didUpdateWidget(covariant LaTeXEditorPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isDark != widget.isDark) {
      _controller.updateTheme(_syntaxTheme);
    }
    if (oldWidget.documentVersion != widget.documentVersion &&
        _controller.text != widget.initialText) {
      _controller.text = widget.initialText;
      _updateCursorMetrics();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onEditorChanged);
    _editorScroll.removeListener(_syncGutterScroll);
    _controller.dispose();
    _editorScroll.dispose();
    _gutterScroll.dispose();
    _findController.dispose();
    _findFocusNode.dispose();
    _editorFocusNode.dispose();
    super.dispose();
  }

  void _syncGutterScroll() {
    if (!_gutterScroll.hasClients) return;
    final target = _editorScroll.offset.clamp(
      _gutterScroll.position.minScrollExtent,
      _gutterScroll.position.maxScrollExtent,
    );
    if (_gutterScroll.offset != target) {
      _gutterScroll.jumpTo(target);
    }
  }

  void _onEditorChanged() {
    _updateCursorMetrics();
    if (_showFindBar && _findController.text.isNotEmpty) {
      _refreshSearch(keepIndex: true);
    }
    if (_showOutline) {
      setState(() => _outline = parseLatexOutline(_controller.text));
    }
    widget.onChanged?.call(_controller.text);
  }

  void _toggleOutline() {
    setState(() {
      _showOutline = !_showOutline;
      if (_showOutline) {
        _outline = parseLatexOutline(_controller.text);
      }
    });
  }

  void _jumpToOutlineItem(OutlineItem item) {
    final safeOffset = item.offset.clamp(0, _controller.text.length);
    _controller.selection = TextSelection.collapsed(offset: safeOffset);
    _editorFocusNode.requestFocus();
    if (_editorScroll.hasClients) {
      final lineHeight = _fontSize * 1.55;
      final target = ((item.lineNumber - 1) * lineHeight - 24).clamp(
        _editorScroll.position.minScrollExtent,
        _editorScroll.position.maxScrollExtent,
      );
      _editorScroll.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  void _updateCursorMetrics() {
    final text = _controller.text;
    final lines = '\n'.allMatches(text).length + 1;
    final words = countLatexWords(text);
    final offset = _controller.selection.isValid
        ? _controller.selection.baseOffset.clamp(0, text.length)
        : 0;
    final before = text.substring(0, offset);
    final lastNewline = before.lastIndexOf('\n');
    final line = '\n'.allMatches(before).length + 1;
    final col = lastNewline < 0 ? offset + 1 : offset - lastNewline;

    if (line != _cursorLine ||
        col != _cursorCol ||
        lines != _lineCount ||
        words != _wordCount) {
      setState(() {
        _cursorLine = line;
        _cursorCol = col;
        _lineCount = lines;
        _wordCount = words;
      });
    }
  }

  void _toggleFindBar() {
    setState(() {
      _showFindBar = !_showFindBar;
      if (_showFindBar) {
        _refreshSearch(keepIndex: false);
      } else {
        _matches = const [];
        _activeMatch = 0;
        _controller.updateSearch(query: '', caseSensitive: _caseSensitive, activeIndex: -1);
      }
    });
    if (_showFindBar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _findFocusNode.requestFocus();
      });
    } else {
      _editorFocusNode.requestFocus();
    }
  }

  void _refreshSearch({bool keepIndex = false}) {
    final query = _findController.text;
    _controller.searchQuery = query;
    _controller.searchCaseSensitive = _caseSensitive;
    final found = _controller.findMatches();
    setState(() {
      _matches = found;
      if (found.isEmpty) {
        _activeMatch = 0;
      } else if (!keepIndex || _activeMatch >= found.length) {
        _activeMatch = 0;
      }
    });
    _controller.updateSearch(
      query: query,
      caseSensitive: _caseSensitive,
      activeIndex: found.isEmpty ? -1 : _activeMatch,
    );
  }

  void _stepMatch(int delta) {
    if (_matches.isEmpty) return;
    final next = (_activeMatch + delta + _matches.length) % _matches.length;
    setState(() => _activeMatch = next);
    _controller.updateSearch(
      query: _findController.text,
      caseSensitive: _caseSensitive,
      activeIndex: next,
    );
    final match = _matches[next];
    _controller.selection = TextSelection(baseOffset: match.start, extentOffset: match.end);
  }

  @override
  Widget build(BuildContext context) {
    final theme = _syntaxTheme;
    final lineHeight = _fontSize * 1.55;
    final monoStyle = TextStyle(
      fontFamily: 'Menlo',
      fontFamilyFallback: const ['Consolas', 'Courier New', 'monospace'],
      fontSize: _fontSize,
      height: 1.55,
      color: theme.text,
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _toggleFindBar,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): _toggleFindBar,
        const SingleActivator(LogicalKeyboardKey.slash, meta: true):
            _controller.toggleLineComments,
        const SingleActivator(LogicalKeyboardKey.slash, control: true):
            _controller.toggleLineComments,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_showFindBar) _toggleFindBar();
        },
      },
      child: ColoredBox(
        color: theme.background,
        child: Column(
          children: [
            _buildToolbar(theme),
            if (_showFindBar) _buildFindBar(theme),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_showOutline) ...[
                    _buildOutlinePanel(theme),
                    Container(width: 1, color: theme.border),
                  ],
                  _buildGutter(theme, monoStyle, lineHeight),
                  Container(width: 1, color: theme.border),
                  Expanded(
                    child: Scrollbar(
                      controller: _editorScroll,
                      child: SingleChildScrollView(
                        controller: _editorScroll,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: TextField(
                          controller: _controller,
                          focusNode: _editorFocusNode,
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          style: monoStyle,
                          cursorColor: theme.command,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isCollapsed: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _buildStatusBar(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(LaTeXSyntaxTheme theme) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.chromeBackground,
        border: Border(bottom: BorderSide(color: theme.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.description_outlined, size: 15, color: theme.gutterText),
          const SizedBox(width: 6),
          Text(
            widget.fileName,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: theme.text,
            ),
          ),
          if (_isDirty) ...[
            const SizedBox(width: 6),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: theme.command,
                shape: BoxShape.circle,
              ),
            ),
          ],
          const Spacer(),
          _IconAction(
            icon: Icons.remove,
            tooltip: 'Decrease font size',
            color: theme.gutterText,
            onPressed: _fontSize > 11 ? () => setState(() => _fontSize -= 1) : null,
          ),
          Text(
            '${_fontSize.toStringAsFixed(0)}pt',
            style: TextStyle(fontSize: 11.5, color: theme.gutterText),
          ),
          _IconAction(
            icon: Icons.add,
            tooltip: 'Increase font size',
            color: theme.gutterText,
            onPressed: _fontSize < 22 ? () => setState(() => _fontSize += 1) : null,
          ),
          const SizedBox(width: 4),
          Container(width: 1, height: 16, color: theme.border),
          const SizedBox(width: 4),
          _IconAction(
            icon: Icons.toc,
            tooltip: 'Document Outline',
            color: _showOutline ? theme.command : theme.gutterText,
            onPressed: _toggleOutline,
          ),
          _IconAction(
            icon: Icons.search,
            tooltip: 'Find (⌘F / Ctrl+F)',
            color: _showFindBar ? theme.command : theme.gutterText,
            onPressed: _toggleFindBar,
          ),
          if (widget.onToggleTheme != null)
            _IconAction(
              icon: widget.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              tooltip: widget.isDark ? 'Switch to light theme' : 'Switch to dark theme',
              color: theme.gutterText,
              onPressed: widget.onToggleTheme,
            ),
        ],
      ),
    );
  }

  Widget _buildFindBar(LaTeXSyntaxTheme theme) {
    final countLabel = _findController.text.isEmpty
        ? ''
        : (_matches.isEmpty ? '0' : '${_activeMatch + 1}/${_matches.length}');
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.gutterBackground,
        border: Border(bottom: BorderSide(color: theme.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 14, color: theme.gutterText),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _findController,
              focusNode: _findFocusNode,
              onChanged: (_) => _refreshSearch(keepIndex: false),
              onSubmitted: (_) => _stepMatch(1),
              style: TextStyle(fontSize: 12.5, color: theme.text),
              decoration: InputDecoration(
                hintText: 'Find in document…',
                hintStyle: TextStyle(color: theme.gutterText, fontSize: 12.5),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          if (countLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                countLabel,
                style: TextStyle(fontSize: 11.5, color: theme.gutterText),
              ),
            ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(30, 24),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              backgroundColor: _caseSensitive ? theme.command.withValues(alpha: 0.16) : null,
            ),
            onPressed: () {
              setState(() => _caseSensitive = !_caseSensitive);
              _refreshSearch(keepIndex: false);
            },
            child: Text(
              'Aa',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _caseSensitive ? theme.command : theme.gutterText,
              ),
            ),
          ),
          _IconAction(
            icon: Icons.keyboard_arrow_up,
            tooltip: 'Previous match',
            color: theme.gutterText,
            onPressed: _matches.isEmpty ? null : () => _stepMatch(-1),
          ),
          _IconAction(
            icon: Icons.keyboard_arrow_down,
            tooltip: 'Next match',
            color: theme.gutterText,
            onPressed: _matches.isEmpty ? null : () => _stepMatch(1),
          ),
          _IconAction(
            icon: Icons.close,
            tooltip: 'Close find bar (Esc)',
            color: theme.gutterText,
            onPressed: _toggleFindBar,
          ),
        ],
      ),
    );
  }

  Widget _buildOutlinePanel(LaTeXSyntaxTheme theme) {
    return Container(
      width: 190,
      color: theme.gutterBackground,
      child: _outline.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No sections found.\nUse \\section{...}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: theme.gutterText),
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: _outline.length,
              itemBuilder: (context, index) {
                final item = _outline[index];
                final indent = 10.0 + (item.level * 12.0);
                return InkWell(
                  onTap: () => _jumpToOutlineItem(item),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(indent, 5, 8, 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: item.level <= 1 ? 12 : 11.5,
                              fontWeight: item.level <= 1
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              color: item.level <= 1
                                  ? theme.text
                                  : theme.gutterText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${item.lineNumber}',
                          style: TextStyle(
                            fontSize: 10,
                            color: theme.gutterText.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildGutter(LaTeXSyntaxTheme theme, TextStyle monoStyle, double lineHeight) {
    final digits = _lineCount.toString().length;
    final gutterWidth = (digits * 9.0 + 22.0).clamp(40.0, 72.0);
    return Container(
      width: gutterWidth,
      color: theme.gutterBackground,
      child: SingleChildScrollView(
        controller: _gutterScroll,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: CustomPaint(
          size: Size(gutterWidth - 16, _lineCount * lineHeight),
          painter: _LineNumberGutterPainter(
            lineCount: _lineCount,
            currentLine: _cursorLine,
            lineHeight: lineHeight,
            baseStyle: monoStyle.copyWith(fontSize: _fontSize - 1),
            activeColor: theme.text,
            inactiveColor: theme.gutterText,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBar(LaTeXSyntaxTheme theme) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.chromeBackground,
        border: Border(top: BorderSide(color: theme.border)),
      ),
      child: Row(
        children: [
          Text(
            'Ln $_cursorLine, Col $_cursorCol',
            style: TextStyle(fontSize: 11, color: theme.gutterText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$_lineCount lines · $_wordCount words',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: theme.gutterText),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'UTF-8   LaTeX',
            style: TextStyle(fontSize: 11, color: theme.gutterText),
          ),
        ],
      ),
    );
  }
}

class _LineNumberGutterPainter extends CustomPainter {
  final int lineCount;
  final int currentLine;
  final double lineHeight;
  final TextStyle baseStyle;
  final Color activeColor;
  final Color inactiveColor;

  _LineNumberGutterPainter({
    required this.lineCount,
    required this.currentLine,
    required this.lineHeight,
    required this.baseStyle,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
    );
    for (var i = 0; i < lineCount; i++) {
      final lineNumber = i + 1;
      final isCurrent = lineNumber == currentLine;
      painter.text = TextSpan(
        text: '$lineNumber',
        style: baseStyle.copyWith(
          color: isCurrent ? activeColor : inactiveColor,
          fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
        ),
      );
      painter.layout(minWidth: size.width, maxWidth: size.width);
      final dy = i * lineHeight + (lineHeight - painter.height) / 2;
      painter.paint(canvas, Offset(0, dy));
    }
  }

  @override
  bool shouldRepaint(covariant _LineNumberGutterPainter oldDelegate) {
    return oldDelegate.lineCount != lineCount ||
        oldDelegate.currentLine != currentLine ||
        oldDelegate.lineHeight != lineHeight ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.baseStyle != baseStyle;
  }
}

class _IconAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback? onPressed;

  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 16),
      color: color,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(4),
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      onPressed: onPressed,
    );
  }
}
