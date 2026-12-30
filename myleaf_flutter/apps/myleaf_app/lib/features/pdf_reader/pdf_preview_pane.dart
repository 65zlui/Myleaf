import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:myleaf_core/myleaf_core.dart';
import 'package:pdfrx/pdfrx.dart';

/// Cross-platform PDF preview powered by `pdfrx`:
/// - Renders compiled PDFs from local file path (desktop) or bytes (Web/remote).
/// - Multi-match text search with on-canvas highlighting and next/prev navigation.
/// - Unified `onInspectPassage` callback triggered from selected text (works on
///   macOS, Windows, Chromebook Web, and future iOS / Android touch selection).
class PdfPreviewPane extends StatefulWidget {
  final String? pdfPath;
  final List<int>? pdfBytes;
  final String documentName;
  final String? timingLabel;
  final bool hasPreflightNote;
  final VoidCallback? onRecompile;
  final VoidCallback? onShowBuildLog;
  final VoidCallback? onExportPdf;
  final VoidCallback? onCloseReader;
  final ValueChanged<HoverContext>? onInspectPassage;

  const PdfPreviewPane({
    super.key,
    this.pdfPath,
    this.pdfBytes,
    this.documentName = 'document.pdf',
    this.timingLabel,
    this.hasPreflightNote = false,
    this.onRecompile,
    this.onShowBuildLog,
    this.onExportPdf,
    this.onCloseReader,
    this.onInspectPassage,
  });

  @override
  State<PdfPreviewPane> createState() => _PdfPreviewPaneState();
}

class _PdfPreviewPaneState extends State<PdfPreviewPane> {
  final PdfViewerController _viewerController = PdfViewerController();
  late final PdfTextSearcher _searcher;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  bool _showSearchBar = false;
  bool _caseSensitive = false;
  String _selectedText = '';
  int _selectedPage = 1;

  @override
  void initState() {
    super.initState();
    _searcher = PdfTextSearcher(_viewerController)..addListener(_onSearchUpdate);
  }

  @override
  void dispose() {
    _searcher.removeListener(_onSearchUpdate);
    _searcher.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    PaintingBinding.instance.imageCache.clear();
    super.dispose();
  }

  void _onSearchUpdate() {
    if (mounted) setState(() {});
  }

  void _toggleSearch() {
    setState(() {
      _showSearchBar = !_showSearchBar;
      if (!_showSearchBar) {
        _searchController.clear();
        _searcher.resetTextSearch();
      }
    });
    if (_showSearchBar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _searchFocus.requestFocus();
      });
    }
  }

  void _runSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _searcher.resetTextSearch();
      return;
    }
    _searcher.startTextSearch(
      trimmed,
      caseInsensitive: !_caseSensitive,
      goToFirstMatch: true,
    );
  }

  Future<void> _handleSelectionChange(PdfTextSelection textSelection) async {
    if (!textSelection.hasSelectedText) {
      if (_selectedText.isNotEmpty && mounted) {
        setState(() => _selectedText = '');
      }
      return;
    }
    final text = (await textSelection.getSelectedText()).trim();
    if (!mounted) return;
    setState(() {
      _selectedText = text;
      _selectedPage = _viewerController.pageNumber ?? 1;
    });
  }

  void _triggerInspect() {
    final passage = _selectedText.trim();
    if (passage.isEmpty) return;
    final context = HoverContext(
      passage: passage,
      surrounding: passage,
      pageNumber: _selectedPage,
      documentName: widget.documentName,
    );
    if (widget.onInspectPassage != null) {
      widget.onInspectPassage!(context);
    } else {
      ScaffoldMessenger.of(this.context).showSnackBar(
        SnackBar(
          content: Text(
            'Inspect (p.$_selectedPage): ${passage.length > 80 ? '${passage.substring(0, 80)}…' : passage}',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  PdfViewerParams _viewerParams() {
    return PdfViewerParams(
      limitRenderingCache: true,
      maxImageBytesCachedOnMemory: 12 * 1024 * 1024, // 12 MB (default 100 MB)
      horizontalCacheExtent: 0.0,
      verticalCacheExtent: 0.2,
      pagePaintCallbacks: [_searcher.pageTextMatchPaintCallback],
      textSelectionParams: PdfTextSelectionParams(
        enabled: true,
        onTextSelectionChange: _handleSelectionChange,
      ),
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      loadingBannerBuilder: (context, bytesDownloaded, totalBytes) {
        return const Center(child: CircularProgressIndicator());
      },
      errorBannerBuilder: (context, error, stackTrace, documentRef) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Failed to render PDF: $error'),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final params = _viewerParams();

    final Widget viewer;
    if (widget.pdfBytes != null && widget.pdfBytes!.isNotEmpty) {
      viewer = PdfViewer.data(
        Uint8List.fromList(widget.pdfBytes!),
        sourceName: widget.documentName,
        controller: _viewerController,
        params: params,
      );
    } else {
      viewer = PdfViewer.file(
        widget.pdfPath!,
        controller: _viewerController,
        params: params,
      );
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true, shift: true):
            _toggleSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true, shift: true):
            _toggleSearch,
      },
      child: Column(
        children: [
          _buildToolbar(scheme),
          if (_showSearchBar) _buildSearchBar(scheme),
          Expanded(
            child: Stack(
              children: [
                viewer,
                if (_selectedText.isNotEmpty)
                  Positioned(
                    right: 14,
                    bottom: 14,
                    child: FilledButton.icon(
                      onPressed: _triggerInspect,
                      icon: const Icon(Icons.translate, size: 16),
                      label: const Text('Inspect / Translate'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(ColorScheme scheme) {
    final pageCount = _viewerController.isReady ? _viewerController.pageCount : 0;
    final pageNum = _viewerController.isReady ? (_viewerController.pageNumber ?? 1) : 0;

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          if (widget.onCloseReader != null) ...[
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 26),
              ),
              onPressed: widget.onCloseReader,
              icon: const Icon(Icons.arrow_back, size: 15),
              label: const Text('Close PDF', style: TextStyle(fontSize: 12)),
            ),
            const VerticalDivider(width: 12, indent: 8, endIndent: 8),
          ],
          Icon(Icons.picture_as_pdf_outlined, size: 15, color: scheme.primary),
          const SizedBox(width: 6),
          if (widget.onCloseReader != null) ...[
            Flexible(
              child: Text(
                widget.documentName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
            const SizedBox(width: 10),
          ],
          if (pageCount > 0)
            Text(
              '$pageNum / $pageCount',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          if (widget.timingLabel != null) ...[
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                widget.timingLabel!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
          if (widget.hasPreflightNote && widget.onShowBuildLog != null) ...[
            const SizedBox(width: 6),
            ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: Icon(Icons.auto_fix_high, size: 13, color: scheme.primary),
              label: const Text('Auto-fixed', style: TextStyle(fontSize: 10.5)),
              tooltip: 'Compatibility rewrite applied. Click to view build log.',
              onPressed: widget.onShowBuildLog,
            ),
          ],
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.zoom_out, size: 17),
            tooltip: 'Zoom out',
            visualDensity: VisualDensity.compact,
            onPressed: _viewerController.isReady ? () => _viewerController.zoomDown() : null,
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in, size: 17),
            tooltip: 'Zoom in',
            visualDensity: VisualDensity.compact,
            onPressed: _viewerController.isReady ? () => _viewerController.zoomUp() : null,
          ),
          IconButton(
            icon: const Icon(Icons.search, size: 17),
            tooltip: 'Find in PDF (⇧⌘F)',
            color: _showSearchBar ? scheme.primary : null,
            visualDensity: VisualDensity.compact,
            onPressed: _toggleSearch,
          ),
          if (widget.onShowBuildLog != null)
            IconButton(
              icon: const Icon(Icons.terminal, size: 16),
              tooltip: 'Build Log',
              visualDensity: VisualDensity.compact,
              onPressed: widget.onShowBuildLog,
            ),
          if (widget.onExportPdf != null)
            IconButton(
              icon: const Icon(Icons.file_download_outlined, size: 17),
              tooltip: 'Export PDF',
              visualDensity: VisualDensity.compact,
              onPressed: widget.onExportPdf,
            ),
          if (widget.onRecompile != null)
            IconButton(
              icon: const Icon(Icons.refresh, size: 17),
              tooltip: 'Recompile',
              visualDensity: VisualDensity.compact,
              onPressed: widget.onRecompile,
            ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(ColorScheme scheme) {
    final total = _searcher.matches.length;
    final current = total == 0 ? 0 : ((_searcher.currentIndex ?? 0) + 1);
    final label = _searchController.text.isEmpty ? '' : '$current/$total';

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 15),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocus,
              onChanged: _runSearch,
              onSubmitted: (_) => _searcher.goToNextMatch(),
              style: const TextStyle(fontSize: 12.5),
              decoration: const InputDecoration(
                hintText: 'Find in PDF…',
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          if (label.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(label, style: Theme.of(context).textTheme.labelSmall),
            ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(30, 24),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              backgroundColor:
                  _caseSensitive ? scheme.primary.withValues(alpha: 0.16) : null,
            ),
            onPressed: () {
              setState(() => _caseSensitive = !_caseSensitive);
              _runSearch(_searchController.text);
            },
            child: const Text('Aa', style: TextStyle(fontSize: 11.5)),
          ),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_up, size: 17),
            tooltip: 'Previous match',
            visualDensity: VisualDensity.compact,
            onPressed: total == 0 ? null : () => _searcher.goToPrevMatch(),
          ),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down, size: 17),
            tooltip: 'Next match',
            visualDensity: VisualDensity.compact,
            onPressed: total == 0 ? null : () => _searcher.goToNextMatch(),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            tooltip: 'Close PDF search',
            visualDensity: VisualDensity.compact,
            onPressed: _toggleSearch,
          ),
        ],
      ),
    );
  }
}
