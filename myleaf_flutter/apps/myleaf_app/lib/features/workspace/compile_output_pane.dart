import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:myleaf_core/myleaf_core.dart';

import '../pdf_reader/pdf_preview_pane.dart';
import 'tex_file_service.dart';
import 'workspace_controller.dart';
import 'workspace_top_bar.dart';

/// Output / preview pane that hosts the real `PdfPreviewPane` once compiled,
/// and shows progress/errors/timings otherwise.
class CompileOutputPane extends StatelessWidget {
  final EditorTabState tab;
  final VoidCallback onCompile;
  final ValueChanged<HoverContext>? onInspectPassage;

  const CompileOutputPane({
    super.key,
    required this.tab,
    required this.onCompile,
    this.onInspectPassage,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (!tab.isCompiling && tab.compileError == null && tab.hasPdf) {
      final timingLabel = tab.lastTimings != null
          ? 'Engine ${(tab.lastTimings!.engine.inMilliseconds / 1000).toStringAsFixed(2)}s'
          : null;
      return PdfPreviewPane(
        key: ValueKey('${tab.id}-${tab.pdfPath}-${tab.pdfBytes?.length ?? 0}'),
        pdfPath: tab.pdfPath,
        pdfBytes: tab.pdfBytes,
        documentName: tab.title,
        timingLabel: timingLabel,
        hasPreflightNote:
            tab.lastBuildLog?.contains('[myleaf preflight]') ?? false,
        onRecompile: onCompile,
        onShowBuildLog: tab.lastBuildLog != null
            ? () => showBuildLogDialog(context, tab.lastBuildLog!)
            : null,
        onExportPdf: () => _exportPdf(context, tab),
        onInspectPassage: onInspectPassage,
      );
    }

    return ColoredBox(
      color: scheme.surfaceContainerLowest,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tab.isCompiling) ...[
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text('Compiling LaTeX…', style: Theme.of(context).textTheme.titleMedium),
                ] else if (tab.compileError != null) ...[
                  Icon(Icons.error_outline, size: 42, color: scheme.error),
                  const SizedBox(height: 10),
                  Text(
                    'Compilation Failed',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: scheme.error,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SelectableText(
                      tab.compileError!,
                      maxLines: 8,
                      style: const TextStyle(
                        fontFamily: 'Menlo',
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: tab.compileError!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Error copied to clipboard'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 15),
                        label: const Text('Copy'),
                      ),
                      if (tab.lastBuildLog != null)
                        TextButton.icon(
                          onPressed: () => showBuildLogDialog(context, tab.lastBuildLog!),
                          icon: const Icon(Icons.terminal, size: 16),
                          label: const Text('View Log'),
                        ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: onCompile,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ] else ...[
                  Icon(Icons.picture_as_pdf_outlined, size: 44, color: scheme.onSurfaceVariant),
                  const SizedBox(height: 12),
                  Text(
                    'PDF Preview',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Press Compile (⌘B / Ctrl+B) to run Tectonic locally on desktop or remotely on Chromebook Web.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: onCompile,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Compile'),
                  ),
                ],
              ],
            ),
          ),
        ),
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
}
