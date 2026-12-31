import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myleaf_core/myleaf_core.dart';

import '../editor/latex_editor_pane.dart';
import '../packages/package_catalog.dart';
import '../settings/app_settings_controller.dart';
import 'compiler_provider.dart';
import 'project_history_controller.dart';
import 'tex_file_service.dart';

class EditorTabState {
  final String id;
  final String title;
  final LaTeXDocument document;
  final String savedText;
  final int documentVersion;
  final bool isCompiling;
  final String? pdfPath;
  final List<int>? pdfBytes;
  final String? readerPdfPath;
  final List<int>? readerPdfBytes;
  final String? readerPdfName;
  final String? lastBuildLog;
  final String? compileError;
  final CompilationTimings? lastTimings;

  const EditorTabState({
    required this.id,
    required this.title,
    required this.document,
    required this.savedText,
    this.documentVersion = 0,
    this.isCompiling = false,
    this.pdfPath,
    this.pdfBytes,
    this.readerPdfPath,
    this.readerPdfBytes,
    this.readerPdfName,
    this.lastBuildLog,
    this.compileError,
    this.lastTimings,
  });

  bool get isDirty => document.sourceText != savedText;

  bool get hasPdf => pdfPath != null || (pdfBytes != null && pdfBytes!.isNotEmpty);

  bool get isPdfReaderMode =>
      readerPdfPath != null || (readerPdfBytes != null && readerPdfBytes!.isNotEmpty);

  EditorTabState copyWith({
    String? title,
    LaTeXDocument? document,
    String? savedText,
    int? documentVersion,
    bool? isCompiling,
    String? pdfPath,
    bool clearPdf = false,
    List<int>? pdfBytes,
    String? readerPdfPath,
    List<int>? readerPdfBytes,
    String? readerPdfName,
    bool clearReaderPdf = false,
    String? lastBuildLog,
    String? compileError,
    bool clearError = false,
    CompilationTimings? lastTimings,
  }) {
    return EditorTabState(
      id: id,
      title: title ?? this.title,
      document: document ?? this.document,
      savedText: savedText ?? this.savedText,
      documentVersion: documentVersion ?? this.documentVersion,
      isCompiling: isCompiling ?? this.isCompiling,
      pdfPath: clearPdf ? null : (pdfPath ?? this.pdfPath),
      pdfBytes: clearPdf ? null : (pdfBytes ?? this.pdfBytes),
      readerPdfPath: clearReaderPdf ? null : (readerPdfPath ?? this.readerPdfPath),
      readerPdfBytes: clearReaderPdf ? null : (readerPdfBytes ?? this.readerPdfBytes),
      readerPdfName: clearReaderPdf ? null : (readerPdfName ?? this.readerPdfName),
      lastBuildLog: lastBuildLog ?? this.lastBuildLog,
      compileError: clearError ? null : (compileError ?? this.compileError),
      lastTimings: lastTimings ?? this.lastTimings,
    );
  }
}

class WorkspaceState {
  final List<EditorTabState> tabs;
  final String activeTabId;
  final List<EditorTabState> closedTabs;

  const WorkspaceState({
    required this.tabs,
    required this.activeTabId,
    this.closedTabs = const [],
  });

  EditorTabState get activeTab {
    return tabs.firstWhere(
      (t) => t.id == activeTabId,
      orElse: () => tabs.first,
    );
  }

  WorkspaceState copyWith({
    List<EditorTabState>? tabs,
    String? activeTabId,
    List<EditorTabState>? closedTabs,
  }) {
    return WorkspaceState(
      tabs: tabs ?? this.tabs,
      activeTabId: activeTabId ?? this.activeTabId,
      closedTabs: closedTabs ?? this.closedTabs,
    );
  }
}

class WorkspaceController extends Notifier<WorkspaceState> {
  int _nextId = 1;
  static const int _maxClosedTabs = 10;

  String _allocId() => 'tab-${_nextId++}';

  @override
  WorkspaceState build() {
    final first = EditorTabState(
      id: _allocId(),
      title: 'paper.tex',
      document: const LaTeXDocument(sourceText: kEditorPocSampleTex),
      savedText: kEditorPocSampleTex,
    );
    return WorkspaceState(tabs: [first], activeTabId: first.id);
  }

  void newTab({String title = 'untitled.tex', String content = LaTeXDocument.defaultTemplate}) {
    final tab = EditorTabState(
      id: _allocId(),
      title: title,
      document: LaTeXDocument(sourceText: content),
      savedText: content,
    );
    state = state.copyWith(
      tabs: [...state.tabs, tab],
      activeTabId: tab.id,
    );
  }

  void openTemplate(Template template) {
    newTab(title: '${template.id}.tex', content: template.content);
  }

  void openFile(OpenedTexFile file) {
    final tab = EditorTabState(
      id: _allocId(),
      title: file.name,
      document: LaTeXDocument(
        sourceText: file.content,
        filePath: file.path,
        encoding: file.encoding,
      ),
      savedText: file.content,
    );
    state = state.copyWith(
      tabs: [...state.tabs, tab],
      activeTabId: tab.id,
    );
    if (file.path != null && file.path!.isNotEmpty) {
      ref.read(projectHistoryProvider.notifier).record(file.path);
    }
  }

  /// Opens a standalone PDF in the active tab without disturbing the underlying
  /// `.tex` document, `savedText`, or `isDirty` state.
  void openPdfReader({
    required String name,
    String? path,
    List<int>? bytes,
  }) {
    if ((path == null || path.isEmpty) && (bytes == null || bytes.isEmpty)) {
      return;
    }
    final active = state.activeTab;
    _patchTab(
      active.id,
      (t) => t.copyWith(
        readerPdfName: name,
        readerPdfPath: path,
        readerPdfBytes: bytes,
      ),
    );
    if (path != null && path.isNotEmpty) {
      ref.read(projectHistoryProvider.notifier).record(path);
    }
  }

  /// Exits standalone PDF reader mode, restoring the tab's `.tex` editor intact.
  void closePdfReader() {
    final active = state.activeTab;
    if (!active.isPdfReaderMode) return;
    _patchTab(active.id, (t) => t.copyWith(clearReaderPdf: true));
  }

  void markSaved(
    String tabId, {
    required String savedText,
    String? filePath,
    String? title,
  }) {
    _patchTab(
      tabId,
      (t) => t.copyWith(
        title: title ?? t.title,
        savedText: savedText,
        document: t.document.copyWith(
          filePath: filePath ?? t.document.filePath,
        ),
      ),
    );
    if (filePath != null && filePath.isNotEmpty) {
      ref.read(projectHistoryProvider.notifier).record(filePath);
    }
  }

  void selectTab(String id) {
    if (state.activeTabId == id) return;
    if (!state.tabs.any((t) => t.id == id)) return;
    state = state.copyWith(activeTabId: id);
  }

  void updateSource(String tabId, String newSource) {
    final updated = state.tabs.map((t) {
      if (t.id != tabId) return t;
      return t.copyWith(document: t.document.copyWith(sourceText: newSource));
    }).toList();
    state = state.copyWith(tabs: updated);
  }

  /// Inserts `\cite{key1, key2}` before `\end{document}` (or appends if missing)
  /// and bumps `documentVersion` so the editor refreshes cleanly.
  void insertCitations(List<BibTeXEntry> entries) {
    if (entries.isEmpty) return;
    final active = state.activeTab;
    final keys = entries.map((e) => e.id).join(', ');
    final citeText = '\\cite{$keys}';
    final source = active.document.sourceText;

    const endMarker = r'\end{document}';
    final markerIndex = source.indexOf(endMarker);
    final String nextSource;
    if (markerIndex >= 0) {
      final prefix = source.substring(0, markerIndex);
      final suffix = source.substring(markerIndex);
      final needsNewline = prefix.isNotEmpty && !prefix.endsWith('\n');
      nextSource = '$prefix${needsNewline ? '\n' : ''}$citeText\n$suffix';
    } else {
      final needsNewline = source.isNotEmpty && !source.endsWith('\n');
      nextSource = '$source${needsNewline ? '\n' : ''}$citeText\n';
    }

    _patchTab(
      active.id,
      (t) => t.copyWith(
        document: t.document.copyWith(sourceText: nextSource),
        documentVersion: t.documentVersion + 1,
      ),
    );
  }

  /// Inserts `\usepackage{<packageName>}` into the active tab's preamble if
  /// not already present. Returns `true` if inserted.
  bool insertPackage(String packageName) {
    final active = state.activeTab;
    final nextSource = insertUsePackageDirective(
      active.document.sourceText,
      packageName,
    );
    if (nextSource == null) return false;
    _patchTab(
      active.id,
      (t) => t.copyWith(
        document: t.document.copyWith(sourceText: nextSource),
        documentVersion: t.documentVersion + 1,
      ),
    );
    return true;
  }

  void closeTab(String id) {
    final index = state.tabs.indexWhere((t) => t.id == id);
    if (index < 0) return;

    final removed = state.tabs[index];
    final nextClosed = [...state.closedTabs, removed];
    if (nextClosed.length > _maxClosedTabs) {
      nextClosed.removeRange(0, nextClosed.length - _maxClosedTabs);
    }

    final remaining = [...state.tabs]..removeAt(index);
    if (remaining.isEmpty) {
      final fresh = EditorTabState(
        id: _allocId(),
        title: 'untitled.tex',
        document: const LaTeXDocument(),
        savedText: LaTeXDocument.defaultTemplate,
      );
      state = WorkspaceState(
        tabs: [fresh],
        activeTabId: fresh.id,
        closedTabs: nextClosed,
      );
      return;
    }

    var nextActive = state.activeTabId;
    if (nextActive == id) {
      final clamped = index >= remaining.length ? remaining.length - 1 : index;
      nextActive = remaining[clamped].id;
    }
    state = WorkspaceState(
      tabs: remaining,
      activeTabId: nextActive,
      closedTabs: nextClosed,
    );
  }

  void reopenClosedTab() {
    if (state.closedTabs.isEmpty) return;
    final nextClosed = [...state.closedTabs];
    final restored = nextClosed.removeLast();
    state = WorkspaceState(
      tabs: [...state.tabs, restored],
      activeTabId: restored.id,
      closedTabs: nextClosed,
    );
  }

  Future<void> compileActiveTab() async {
    final target = state.activeTab;
    if (target.isCompiling) return;

    _patchTab(
      target.id,
      (t) => t.copyWith(isCompiling: true, clearError: true),
    );

    final compiler = ref.read(latexCompilerProvider);
    final bundleUrl = ref.read(appSettingsProvider).tectonicBundleUrl;
    final result = await compiler.compile(
      source: target.document.sourceText,
      documentPath: target.document.filePath,
      encoding: target.document.encoding,
      bundleUrl: bundleUrl.isEmpty ? null : bundleUrl,
    );

    if (!state.tabs.any((t) => t.id == target.id)) return;

    if (result.success) {
      _patchTab(
        target.id,
        (t) => t.copyWith(
          isCompiling: false,
          pdfPath: result.pdfPath,
          pdfBytes: result.pdfBytes,
          lastBuildLog: result.log,
          clearError: true,
          lastTimings: result.timings,
        ),
      );
    } else {
      _patchTab(
        target.id,
        (t) => t.copyWith(
          isCompiling: false,
          lastBuildLog: result.log,
          compileError: result.errorMessage,
          lastTimings: result.timings,
        ),
      );
    }
  }

  void _patchTab(String id, EditorTabState Function(EditorTabState) transform) {
    final updated = state.tabs.map((t) => t.id == id ? transform(t) : t).toList();
    state = state.copyWith(tabs: updated);
  }
}

final workspaceProvider = NotifierProvider<WorkspaceController, WorkspaceState>(
  WorkspaceController.new,
);
