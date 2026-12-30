import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/assistant/assistant_controller.dart';
import '../features/assistant/hover_explanation_card.dart';
import '../features/editor/latex_editor_pane.dart';
import '../features/pdf_reader/pdf_preview_pane.dart';
import '../features/settings/app_settings_controller.dart';
import '../features/settings/performance_monitor_controller.dart';
import '../features/settings/settings_dialog.dart';
import '../features/workspace/compile_output_pane.dart';
import '../features/workspace/tex_file_service.dart';
import '../features/workspace/workspace_controller.dart';
import '../features/workspace/workspace_top_bar.dart';

/// 3-tier adaptive workspace shell:
/// - Desktop (>= 1024px): MacBook / Windows / Chromebook — TabBar + resizable split view
/// - Tablet  (600..1023px): iPad / touch Chromebook — TabBar + toggleable Editor / Output
/// - Mobile  (< 600px): future iOS / Android — bottom navigation (Editor / PDF / Assistant)
class ResponsiveShell extends ConsumerStatefulWidget {
  final bool isDark;
  final VoidCallback? onToggleTheme;

  const ResponsiveShell({
    super.key,
    this.isDark = false,
    this.onToggleTheme,
  });

  @override
  ConsumerState<ResponsiveShell> createState() => _ResponsiveShellState();
}

class _ResponsiveShellState extends ConsumerState<ResponsiveShell> {
  int _mobileIndex = 0;
  double _splitFraction = 0.56;
  Timer? _autoSaveTimer;

  @override
  void initState() {
    super.initState();
    _autoSaveTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _runAutoSaveTick(),
    );
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    super.dispose();
  }

  Future<void> _runAutoSaveTick() async {
    if (!mounted) return;
    if (!ref.read(appSettingsProvider).autoSaveEnabled) return;
    final workspace = ref.read(workspaceProvider);
    final controller = ref.read(workspaceProvider.notifier);
    for (final tab in workspace.tabs) {
      final path = tab.document.filePath;
      if (!tab.isDirty || path == null || path.isEmpty) continue;
      final content = tab.document.sourceText;
      try {
        final saved = await TexFileService.save(
          content: content,
          suggestedName: tab.title,
          encoding: tab.document.encoding,
          existingPath: path,
        );
        if (saved != null) {
          controller.markSaved(
            tab.id,
            savedText: content,
            filePath: saved.path,
            title: saved.name,
          );
        }
      } catch (_) {
        // Silent best-effort auto-save; manual save surfaces errors.
      }
    }
  }

  Widget _buildEditor(EditorTabState active, WorkspaceController controller) {
    return LaTeXEditorPane(
      key: ValueKey(active.id),
      fileName: active.title,
      initialText: active.document.sourceText,
      documentVersion: active.documentVersion,
      isDark: widget.isDark,
      onToggleTheme: widget.onToggleTheme,
      onChanged: (text) => controller.updateSource(active.id, text),
    );
  }

  Future<void> _handleOpen(WorkspaceController controller) async {
    try {
      final opened = await TexFileService.pickAndOpen();
      if (opened != null) controller.openFile(opened);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open file: $e')),
      );
    }
  }

  Future<void> _handleOpenPdf(WorkspaceController controller) async {
    try {
      final opened = await TexFileService.pickAndOpenPdf();
      if (opened == null) return;
      controller.openPdfReader(
        name: opened.name,
        path: opened.path,
        bytes: opened.bytes,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open PDF: $e')),
      );
    }
  }

  Widget _buildStandalonePdfReader(
    EditorTabState active,
    WorkspaceController controller,
    AssistantState assistant,
    AssistantController assistantController, {
    required bool showOverlayCard,
    VoidCallback? onInspectComplete,
  }) {
    final pane = PdfPreviewPane(
      key: ValueKey('reader-${active.id}-${active.readerPdfPath ?? active.readerPdfName}'),
      pdfPath: active.readerPdfPath,
      pdfBytes: active.readerPdfBytes,
      documentName: active.readerPdfName ?? 'document.pdf',
      onCloseReader: controller.closePdfReader,
      onExportPdf: () async {
        try {
          final saved = await TexFileService.exportPdf(
            suggestedName: active.readerPdfName ?? 'document.pdf',
            pdfPath: active.readerPdfPath,
            pdfBytes: active.readerPdfBytes,
          );
          if (saved == null || !mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Exported ${saved.name}'),
              duration: const Duration(seconds: 2),
            ),
          );
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to export PDF: $e')),
          );
        }
      },
      onInspectPassage: (ctx) {
        assistantController.inspect(ctx);
        onInspectComplete?.call();
      },
    );
    if (!showOverlayCard) return pane;
    return Stack(
      children: [
        pane,
        if (assistant.hasVisibleCard)
          Positioned(
            right: 16,
            bottom: 16,
            child: HoverExplanationCard(
              state: assistant,
              onClose: assistantController.clearCard,
            ),
          ),
      ],
    );
  }

  Future<void> _handleCloseActiveTab(
    EditorTabState active,
    WorkspaceController controller,
  ) async {
    if (active.isPdfReaderMode) {
      controller.closePdfReader();
      return;
    }
    if (active.isDirty) {
      final confirmed = await confirmCloseDirtyTab(context, active.title);
      if (!confirmed) return;
    }
    controller.closeTab(active.id);
  }

  void _selectTabByIndex(WorkspaceState workspace, WorkspaceController controller, int index) {
    if (index < 0 || index >= workspace.tabs.length) return;
    controller.selectTab(workspace.tabs[index].id);
  }

  Future<void> _handleSave(
    EditorTabState tab,
    WorkspaceController controller, {
    required bool saveAs,
  }) async {
    try {
      final content = tab.document.sourceText;
      final saved = saveAs
          ? await TexFileService.saveAs(
              content: content,
              suggestedName: tab.title,
              encoding: tab.document.encoding,
            )
          : await TexFileService.save(
              content: content,
              suggestedName: tab.title,
              encoding: tab.document.encoding,
              existingPath: tab.document.filePath,
            );
      if (saved == null) return;
      controller.markSaved(
        tab.id,
        savedText: content,
        filePath: saved.path,
        title: saved.name,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved ${saved.name}'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save file: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final controller = ref.read(workspaceProvider.notifier);
    final assistant = ref.watch(assistantProvider);
    final assistantController = ref.read(assistantProvider.notifier);
    final active = workspace.activeTab;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true):
            controller.compileActiveTab,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true):
            controller.compileActiveTab,
        const SingleActivator(LogicalKeyboardKey.keyO, meta: true): () =>
            _handleOpen(controller),
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): () =>
            _handleOpen(controller),
        const SingleActivator(LogicalKeyboardKey.keyO, meta: true, shift: true):
            () => _handleOpenPdf(controller),
        const SingleActivator(LogicalKeyboardKey.keyO, control: true, shift: true):
            () => _handleOpenPdf(controller),
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
            _handleSave(active, controller, saveAs: false),
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            _handleSave(active, controller, saveAs: false),
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true, shift: true):
            () => _handleSave(active, controller, saveAs: true),
        const SingleActivator(LogicalKeyboardKey.keyS, control: true, shift: true):
            () => _handleSave(active, controller, saveAs: true),
        const SingleActivator(LogicalKeyboardKey.keyT, meta: true):
            controller.newTab,
        const SingleActivator(LogicalKeyboardKey.keyT, control: true):
            controller.newTab,
        const SingleActivator(LogicalKeyboardKey.keyT, meta: true, shift: true):
            controller.reopenClosedTab,
        const SingleActivator(LogicalKeyboardKey.keyT, control: true, shift: true):
            controller.reopenClosedTab,
        const SingleActivator(LogicalKeyboardKey.keyW, meta: true): () =>
            _handleCloseActiveTab(active, controller),
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () =>
            _handleCloseActiveTab(active, controller),
        const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () =>
            _selectTabByIndex(workspace, controller, 0),
        const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () =>
            _selectTabByIndex(workspace, controller, 1),
        const SingleActivator(LogicalKeyboardKey.digit3, meta: true): () =>
            _selectTabByIndex(workspace, controller, 2),
        const SingleActivator(LogicalKeyboardKey.digit4, meta: true): () =>
            _selectTabByIndex(workspace, controller, 3),
        const SingleActivator(LogicalKeyboardKey.digit5, meta: true): () =>
            _selectTabByIndex(workspace, controller, 4),
        const SingleActivator(LogicalKeyboardKey.digit6, meta: true): () =>
            _selectTabByIndex(workspace, controller, 5),
        const SingleActivator(LogicalKeyboardKey.digit7, meta: true): () =>
            _selectTabByIndex(workspace, controller, 6),
        const SingleActivator(LogicalKeyboardKey.digit8, meta: true): () =>
            _selectTabByIndex(workspace, controller, 7),
        const SingleActivator(LogicalKeyboardKey.digit9, meta: true): () =>
            _selectTabByIndex(workspace, controller, workspace.tabs.length - 1),
        const SingleActivator(LogicalKeyboardKey.comma, meta: true): () =>
            showSettingsDialog(context),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
            showSettingsDialog(context),
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) =>
            ref.read(performanceMonitorProvider.notifier).recordUserActivity(),
        onPointerMove: (_) =>
            ref.read(performanceMonitorProvider.notifier).recordUserActivity(),
        child: Focus(
          autofocus: true,
          onKeyEvent: (_, __) {
            ref.read(performanceMonitorProvider.notifier).recordUserActivity();
            return KeyEventResult.ignored;
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              if (width >= 1024) {
                return _buildDesktopLayout(
                  width,
                  active,
                  controller,
                  assistant,
                  assistantController,
                );
              }
              if (width >= 600) {
                return _buildTabletLayout(
                  active,
                  controller,
                  assistant,
                  assistantController,
                );
              }
              return _buildMobileLayout(
                active,
                controller,
                assistant,
                assistantController,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(
    double totalWidth,
    EditorTabState active,
    WorkspaceController controller,
    AssistantState assistant,
    AssistantController assistantController,
  ) {
    return Scaffold(
      body: Column(
        children: [
          WorkspaceTopBar(
            isDark: widget.isDark,
            onToggleTheme: widget.onToggleTheme,
          ),
          Expanded(
            child: active.isPdfReaderMode
                ? _buildStandalonePdfReader(
                    active,
                    controller,
                    assistant,
                    assistantController,
                    showOverlayCard: true,
                  )
                : Row(
                    children: [
                      SizedBox(
                        width: (totalWidth * _splitFraction).clamp(360.0, totalWidth - 300.0),
                        child: _buildEditor(active, controller),
                      ),
                      MouseRegion(
                        cursor: SystemMouseCursors.resizeColumn,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragUpdate: (details) {
                            setState(() {
                              _splitFraction =
                                  (_splitFraction + details.delta.dx / totalWidth)
                                      .clamp(0.3, 0.78);
                            });
                          },
                          child: Container(
                            width: 5,
                            color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            CompileOutputPane(
                              tab: active,
                              onCompile: controller.compileActiveTab,
                              onInspectPassage: assistantController.inspect,
                            ),
                            if (assistant.hasVisibleCard)
                              Positioned(
                                right: 16,
                                bottom: 16,
                                child: HoverExplanationCard(
                                  state: assistant,
                                  onClose: assistantController.clearCard,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabletLayout(
    EditorTabState active,
    WorkspaceController controller,
    AssistantState assistant,
    AssistantController assistantController,
  ) {
    return Scaffold(
      body: Column(
        children: [
          WorkspaceTopBar(
            isDark: widget.isDark,
            onToggleTheme: widget.onToggleTheme,
          ),
          Expanded(
            child: active.isPdfReaderMode
                ? _buildStandalonePdfReader(
                    active,
                    controller,
                    assistant,
                    assistantController,
                    showOverlayCard: true,
                  )
                : _buildEditor(active, controller),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout(
    EditorTabState active,
    WorkspaceController controller,
    AssistantState assistant,
    AssistantController assistantController,
  ) {
    Widget content;
    switch (_mobileIndex) {
      case 0:
        content = active.isPdfReaderMode
            ? _buildStandalonePdfReader(
                active,
                controller,
                assistant,
                assistantController,
                showOverlayCard: false,
                onInspectComplete: () => setState(() => _mobileIndex = 2),
              )
            : _buildEditor(active, controller);
        break;
      case 1:
        content = CompileOutputPane(
          tab: active,
          onCompile: controller.compileActiveTab,
          onInspectPassage: (ctx) {
            assistantController.inspect(ctx);
            setState(() => _mobileIndex = 2);
          },
        );
        break;
      default:
        content = Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: assistant.hasVisibleCard
                ? HoverExplanationCard(
                    state: assistant,
                    onClose: assistantController.clearCard,
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Select a passage in the PDF tab to translate & explain.'),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => showSettingsDialog(context, initialTab: 3),
                        icon: const Icon(Icons.settings_outlined, size: 16),
                        label: const Text('Assistant Settings'),
                      ),
                    ],
                  ),
          ),
        );
        break;
    }

    return Scaffold(
      body: SafeArea(child: content),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _mobileIndex,
        onDestinationSelected: (index) => setState(() => _mobileIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.edit_note), label: 'Editor'),
          NavigationDestination(icon: Icon(Icons.picture_as_pdf), label: 'PDF'),
          NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'Assistant'),
        ],
      ),
    );
  }
}
