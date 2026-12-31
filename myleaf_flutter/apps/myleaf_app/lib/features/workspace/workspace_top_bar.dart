import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bibtex/bibtex_import_dialog.dart';
import '../packages/package_manager_dialog.dart';
import '../settings/settings_dialog.dart';
import '../templates/template_picker_dialog.dart';
import 'compiler_provider.dart';
import 'docx_export_service.dart';
import 'project_history_controller.dart';
import 'tex_file_service.dart';
import 'workspace_controller.dart';

Future<bool> confirmCloseDirtyTab(BuildContext context, String title) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Unsaved Changes'),
      content: Text('"$title" has unsaved changes. Close anyway?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Discard & Close'),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<void> showBuildLogDialog(BuildContext context, String log) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 520),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.terminal, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Build Log',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 18),
                    tooltip: 'Copy log',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: log));
                    },
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  child: SelectableText(
                    log.isEmpty ? '(No build output)' : log,
                    style: const TextStyle(
                      fontFamily: 'Menlo',
                      fontFamilyFallback: ['Consolas', 'monospace'],
                      fontSize: 11.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class WorkspaceTopBar extends ConsumerWidget {
  final bool isDark;
  final VoidCallback? onToggleTheme;

  const WorkspaceTopBar({
    super.key,
    required this.isDark,
    this.onToggleTheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceProvider);
    final controller = ref.read(workspaceProvider.notifier);
    final history = ref.watch(projectHistoryProvider);
    final historyController = ref.read(projectHistoryProvider.notifier);
    final engineAsync = ref.watch(compilerEngineVersionProvider);
    final scheme = Theme.of(context).colorScheme;
    final active = workspace.activeTab;

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: workspace.tabs.length,
              itemBuilder: (context, index) {
                final tab = workspace.tabs[index];
                final isSelected = tab.id == workspace.activeTabId;
                return _TabChip(
                  tab: tab,
                  isSelected: isSelected,
                  onTap: () => controller.selectTab(tab.id),
                  onClose: () async {
                    if (tab.isDirty) {
                      final confirmed = await confirmCloseDirtyTab(context, tab.title);
                      if (!confirmed) return;
                    }
                    controller.closeTab(tab.id);
                  },
                );
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 17),
            tooltip: 'New Tab (⌘T)',
            visualDensity: VisualDensity.compact,
            onPressed: () => controller.newTab(),
          ),
          IconButton(
            icon: const Icon(Icons.folder_open_outlined, size: 16),
            tooltip: 'Open .tex (⌘O)',
            visualDensity: VisualDensity.compact,
            onPressed: () => _openTex(context, controller),
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            tooltip: 'Open PDF (⇧⌘O)',
            visualDensity: VisualDensity.compact,
            onPressed: () => _openPdf(context, controller),
          ),
          _RecentFilesMenu(
            history: history,
            onSelect: (path) => _openRecent(context, path, controller, historyController),
            onClear: historyController.clear,
          ),
          IconButton(
            icon: const Icon(Icons.save_outlined, size: 16),
            tooltip: 'Save (⌘S)',
            visualDensity: VisualDensity.compact,
            onPressed: active.isPdfReaderMode
                ? null
                : () => _saveTex(context, active, controller, saveAs: false),
          ),
          IconButton(
            icon: const Icon(Icons.dashboard_outlined, size: 16),
            tooltip: 'Templates (19 encrypted)',
            visualDensity: VisualDensity.compact,
            onPressed: () async {
              final selected = await showTemplatePickerDialog(context);
              if (selected != null) {
                controller.openTemplate(selected);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.menu_book_outlined, size: 16),
            tooltip: 'Import BibTeX',
            visualDensity: VisualDensity.compact,
            onPressed: () async {
              final entries = await showBibTeXImportDialog(context);
              if (entries != null && entries.isNotEmpty) {
                controller.insertCitations(entries);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.extension_outlined, size: 16),
            tooltip: 'Package Manager',
            visualDensity: VisualDensity.compact,
            onPressed: () => showPackageManagerDialog(context),
          ),
          if (workspace.closedTabs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.restore, size: 16),
              tooltip: 'Reopen Closed Tab',
              visualDensity: VisualDensity.compact,
              onPressed: controller.reopenClosedTab,
            ),
          const VerticalDivider(width: 12, indent: 8, endIndent: 8),
          _EngineStatusDot(engineAsync: engineAsync),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 26),
              ),
              onPressed: active.isCompiling ? null : controller.compileActiveTab,
              icon: active.isCompiling
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_rounded, size: 16),
              label: Text(
                active.isCompiling ? 'Compiling' : 'Compile',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Export',
            icon: const Icon(Icons.file_upload_outlined, size: 16),
            padding: EdgeInsets.zero,
            onSelected: (value) {
              if (value == 'pdf') {
                _exportPdf(context, active);
              } else if (value == 'docx') {
                _exportDocx(context, active);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'pdf',
                enabled: active.hasPdf,
                child: const Row(
                  children: [
                    Icon(Icons.picture_as_pdf_outlined, size: 16),
                    SizedBox(width: 8),
                    Text('Export PDF (.pdf)'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'docx',
                child: Row(
                  children: [
                    Icon(Icons.description_outlined, size: 16),
                    SizedBox(width: 8),
                    Text('Export Word (.docx)'),
                  ],
                ),
              ),
            ],
          ),
          if (active.lastBuildLog != null)
            IconButton(
              icon: const Icon(Icons.terminal, size: 16),
              tooltip: 'Build Log',
              visualDensity: VisualDensity.compact,
              onPressed: () => showBuildLogDialog(context, active.lastBuildLog!),
            ),
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 16),
            tooltip: 'Settings (⌘,)',
            visualDensity: VisualDensity.compact,
            onPressed: () => showSettingsDialog(context),
          ),
          if (onToggleTheme != null)
            IconButton(
              icon: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                size: 16,
              ),
              tooltip: isDark ? 'Light mode' : 'Dark mode',
              visualDensity: VisualDensity.compact,
              onPressed: onToggleTheme,
            ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Future<void> _exportPdf(BuildContext context, EditorTabState tab) async {
    try {
      final saved = await TexFileService.exportPdf(
        suggestedName: tab.title,
        pdfPath: tab.pdfPath,
        pdfBytes: tab.pdfBytes,
      );
      if (saved == null || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported ${saved.name}'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to export PDF: $e')),
      );
    }
  }

  Future<void> _exportDocx(BuildContext context, EditorTabState tab) async {
    try {
      final saved = await DocxExportService.exportDocx(
        source: tab.document.sourceText,
        suggestedName: tab.title,
        encoding: tab.document.encoding,
        documentPath: tab.document.filePath,
      );
      if (saved == null || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported ${saved.name}'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to export Word: $e')),
      );
    }
  }

  Future<void> _openTex(BuildContext context, WorkspaceController controller) async {
    try {
      final opened = await TexFileService.pickAndOpen();
      if (opened == null) return;
      controller.openFile(opened);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open file: $e')),
      );
    }
  }

  Future<void> _openPdf(BuildContext context, WorkspaceController controller) async {
    try {
      final opened = await TexFileService.pickAndOpenPdf();
      if (opened == null) return;
      controller.openPdfReader(
        name: opened.name,
        path: opened.path,
        bytes: opened.bytes,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open PDF: $e')),
      );
    }
  }

  Future<void> _openRecent(
    BuildContext context,
    String path,
    WorkspaceController controller,
    ProjectHistoryController historyController,
  ) async {
    try {
      if (path.toLowerCase().endsWith('.pdf')) {
        final opened = await TexFileService.openPdfByPath(path);
        if (opened == null) {
          await historyController.remove(path);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('File not found: $path')),
          );
          return;
        }
        controller.openPdfReader(
          name: opened.name,
          path: opened.path,
          bytes: opened.bytes,
        );
      } else {
        final opened = await TexFileService.openTexByPath(path);
        if (opened == null) {
          await historyController.remove(path);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('File not found: $path')),
          );
          return;
        }
        controller.openFile(opened);
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open recent file: $e')),
      );
    }
  }

  Future<void> _saveTex(
    BuildContext context,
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
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved ${saved.name}'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save file: $e')),
      );
    }
  }
}

class _TabChip extends StatelessWidget {
  final EditorTabState tab;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _TabChip({
    required this.tab,
    required this.isSelected,
    required this.onTap,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 180),
        padding: const EdgeInsets.only(left: 12, right: 6),
        decoration: BoxDecoration(
          color: isSelected ? scheme.surface : Colors.transparent,
          border: Border(
            right: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
            bottom: BorderSide(
              color: isSelected ? scheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              tab.isPdfReaderMode
                  ? Icons.picture_as_pdf_outlined
                  : Icons.article_outlined,
              size: 13,
              color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                tab.isPdfReaderMode ? (tab.readerPdfName ?? tab.title) : tab.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
            ),
            if (tab.isDirty) ...[
              const SizedBox(width: 5),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
            const SizedBox(width: 2),
            InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: onClose,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(
                  Icons.close,
                  size: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentFilesMenu extends StatelessWidget {
  final List<String> history;
  final ValueChanged<String> onSelect;
  final VoidCallback onClear;

  const _RecentFilesMenu({
    required this.history,
    required this.onSelect,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Recent Files',
      icon: const Icon(Icons.history, size: 16),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 340),
      onSelected: (value) {
        if (value == '__clear__') {
          onClear();
        } else {
          onSelect(value);
        }
      },
      itemBuilder: (context) {
        if (history.isEmpty) {
          return const [
            PopupMenuItem<String>(
              enabled: false,
              child: Text('No recent files'),
            ),
          ];
        }
        return [
          for (final path in history)
            PopupMenuItem<String>(
              value: path,
              child: Row(
                children: [
                  Icon(
                    path.toLowerCase().endsWith('.pdf')
                        ? Icons.picture_as_pdf_outlined
                        : Icons.article_outlined,
                    size: 15,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      path.split(RegExp(r'[/\\]')).last,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          const PopupMenuDivider(),
          const PopupMenuItem<String>(
            value: '__clear__',
            child: Text('Clear Recent'),
          ),
        ];
      },
    );
  }
}

class _EngineStatusDot extends StatelessWidget {
  final AsyncValue<String?> engineAsync;

  const _EngineStatusDot({required this.engineAsync});

  @override
  Widget build(BuildContext context) {
    return engineAsync.when(
      loading: () => const Tooltip(
        message: 'Detecting LaTeX engine…',
        child: SizedBox(
          width: 10,
          height: 10,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
      ),
      error: (_, __) => const Tooltip(
        message: 'Engine detection failed',
        child: Icon(Icons.error_outline, size: 14, color: Colors.red),
      ),
      data: (version) => Tooltip(
        message: version != null ? '$version ready' : 'No local LaTeX engine detected',
        child: Icon(
          version != null ? Icons.check_circle : Icons.cancel,
          size: 14,
          color: version != null ? Colors.green : Colors.orange,
        ),
      ),
    );
  }
}
