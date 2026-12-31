import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myleaf_app/features/assistant/assistant_controller.dart';
import 'package:myleaf_app/features/editor/document_outline.dart';
import 'package:myleaf_app/features/editor/latex_highlighting_controller.dart';
import 'package:myleaf_app/features/packages/package_catalog.dart';
import 'package:myleaf_app/features/settings/app_settings_controller.dart';
import 'package:myleaf_app/features/settings/performance_monitor_controller.dart';
import 'package:myleaf_app/features/storage/platform_stores.dart';
import 'package:myleaf_app/features/workspace/compiler_provider.dart';
import 'package:myleaf_app/features/workspace/project_history_controller.dart';
import 'package:myleaf_app/features/workspace/tex_file_service.dart';
import 'package:myleaf_app/features/workspace/workspace_controller.dart';
import 'package:myleaf_app/main.dart';
import 'package:myleaf_core/myleaf_core.dart';

class _FakeSecretStore implements SecretStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      values.remove(key);
    } else {
      values[key] = trimmed;
    }
  }
}

class _FakeKeyValueStore implements KeyValueStore {
  final Map<String, Object?> values = {};

  @override
  Future<String?> getString(String key) async => values[key] as String?;

  @override
  Future<void> setString(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;

  @override
  Future<void> setBool(String key, bool value) async {
    values[key] = value;
  }

  @override
  Future<List<String>> getStringList(String key) async {
    final list = values[key] as List<String>?;
    return list == null ? const [] : List<String>.from(list);
  }

  @override
  Future<void> setStringList(String key, List<String> value) async {
    values[key] = List<String>.from(value);
  }
}

class _StubCompiler implements LaTeXCompiler {
  @override
  Future<String?> detectEngineVersion() async => 'Tectonic Stub 1.0';

  @override
  Future<CompilationResult> compile({
    required String source,
    String? documentPath,
    TextFileEncoding encoding = TextFileEncoding.utf8,
    String? bundleUrl,
  }) async {
    return const CompilationResult.success(
      pdfPath: '/tmp/stub.pdf',
      log: 'stub ok',
      timings: CompilationTimings(
        engine: Duration(milliseconds: 120),
        total: Duration(milliseconds: 150),
      ),
    );
  }
}

void main() {
  testWidgets('renders desktop split layout with workspace top bar and editor',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          latexCompilerProvider.overrideWithValue(_StubCompiler()),
        ],
        child: const MyleafApp(),
      ),
    );
    await tester.pump();
    expect(find.text('paper.tex'), findsWidgets);
    expect(find.text('PDF Preview'), findsOneWidget);
    expect(find.text('UTF-8   LaTeX'), findsOneWidget);
  });

  testWidgets('renders mobile bottom navigation at compact width', (tester) async {
    tester.view.physicalSize = const Size(420, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          latexCompilerProvider.overrideWithValue(_StubCompiler()),
        ],
        child: const MyleafApp(),
      ),
    );
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('PDF'));
    await tester.pump();
    expect(find.text('PDF Preview'), findsOneWidget);
  });

  test('workspace supports multi-tab lifecycle, reopen, and compile', () async {
    final container = ProviderContainer(
      overrides: [
        latexCompilerProvider.overrideWithValue(_StubCompiler()),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(workspaceProvider.notifier);
    ctrl.newTab(title: 'second.tex', content: 'hello');
    expect(container.read(workspaceProvider).tabs.length, 2);

    final secondId = container.read(workspaceProvider).activeTabId;
    ctrl.updateSource(secondId, 'edited');
    expect(container.read(workspaceProvider).activeTab.isDirty, isTrue);

    await ctrl.compileActiveTab();
    expect(container.read(workspaceProvider).activeTab.pdfPath, '/tmp/stub.pdf');

    ctrl.closeTab(secondId);
    expect(container.read(workspaceProvider).tabs.length, 1);
    expect(container.read(workspaceProvider).closedTabs.length, 1);

    ctrl.reopenClosedTab();
    expect(container.read(workspaceProvider).tabs.length, 2);
    expect(container.read(workspaceProvider).activeTab.document.sourceText, 'edited');
  });

  test('workspace inserts BibTeX citations before end document', () {
    final container = ProviderContainer(
      overrides: [
        latexCompilerProvider.overrideWithValue(_StubCompiler()),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(workspaceProvider.notifier);
    ctrl.newTab(
      title: 'cite.tex',
      content: '\\begin{document}\nHello\n\\end{document}\n',
    );
    final vBefore = container.read(workspaceProvider).activeTab.documentVersion;

    ctrl.insertCitations(const [
      BibTeXEntry(id: 'vaswani2017', type: 'inproceedings', fields: {}),
      BibTeXEntry(id: 'DBLP:conf/chi/Smith+24', type: 'inproceedings', fields: {}),
    ]);

    final tab = container.read(workspaceProvider).activeTab;
    expect(tab.documentVersion, vBefore + 1);
    expect(
      tab.document.sourceText,
      contains(r'\cite{vaswani2017, DBLP:conf/chi/Smith+24}' '\n' r'\end{document}'),
    );
  });

  test('TexFileService preserves UTF-8 and falls back to Latin-1', () {
    final utf8Bytes = Uint8List.fromList('中文 LaTeX'.codeUnits.expand((c) => c < 128 ? [c] : [0xC3, 0xA9]).toList());
    // Valid ASCII/Latin-1 bytes containing 0xE9 ('é') which is invalid standalone UTF-8.
    final latin1Bytes = Uint8List.fromList([0x63, 0x61, 0x66, 0xE9]);
    final decodedLatin1 = TexFileService.decodeTexBytes(latin1Bytes);
    expect(decodedLatin1.encoding, TextFileEncoding.latin1);
    expect(decodedLatin1.content, 'café');

    final decodedUtf8 = TexFileService.decodeTexBytes(
      TexFileService.encodeTex('你好 LaTeX', TextFileEncoding.utf8),
    );
    expect(decodedUtf8.encoding, TextFileEncoding.utf8);
    expect(decodedUtf8.content, '你好 LaTeX');
    expect(utf8Bytes.isNotEmpty, isTrue);
  });

  test('workspace tracks opened file and clears dirty state on markSaved', () {
    final container = ProviderContainer(
      overrides: [
        latexCompilerProvider.overrideWithValue(_StubCompiler()),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(workspaceProvider.notifier);
    ctrl.openFile(const OpenedTexFile(
      name: 'notes.tex',
      path: '/tmp/notes.tex',
      content: 'initial',
      encoding: TextFileEncoding.utf8,
    ));
    final tab = container.read(workspaceProvider).activeTab;
    expect(tab.title, 'notes.tex');
    expect(tab.isDirty, isFalse);

    ctrl.updateSource(tab.id, 'modified');
    expect(container.read(workspaceProvider).activeTab.isDirty, isTrue);

    ctrl.markSaved(tab.id, savedText: 'modified', filePath: '/tmp/notes.tex');
    expect(container.read(workspaceProvider).activeTab.isDirty, isFalse);
  });

  testWidgets('highlights LaTeX environments, commands, math, and comments',
      (tester) async {
    late TextSpan built;
    final controller = LaTeXHighlightingController(
      text: r'\begin{document} \textbf{Hi} $x+1$ % \emph{comment}',
      syntaxTheme: LaTeXSyntaxTheme.light,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            built = controller.buildTextSpan(context: context, withComposing: true);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    final children = (built.children ?? const []).whereType<TextSpan>().toList();
    Color? colorFor(String needle) => children
        .firstWhere((span) => (span.text ?? '').contains(needle))
        .style
        ?.color;

    expect(colorFor(r'\begin'), LaTeXSyntaxTheme.light.environmentKeyword);
    expect(colorFor(r'\textbf'), LaTeXSyntaxTheme.light.command);
    expect(colorFor('x+1'), LaTeXSyntaxTheme.light.mathContent);
    expect(colorFor(r'\emph'), LaTeXSyntaxTheme.light.comment);
  });

  test('assistant explains passage via injected backend and caches result', () async {
    var calls = 0;
    final container = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(_FakeSecretStore()),
        keyValueStoreProvider.overrideWithValue(_FakeKeyValueStore()),
        assistantBackendFactoryProvider.overrideWithValue(
          (_) => _StubAssistantBackend(() {
            calls++;
            return '{"translation":"你好","role":"开场"}';
          }),
        ),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(assistantProvider.notifier);
    const ctx = HoverContext(passage: 'Hello world', surrounding: 'Hello world.');

    await ctrl.inspect(ctx);
    expect(container.read(assistantProvider).errorMessage, contains('API key'));

    await ctrl.updateSettings(
      baseUrl: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
      apiKey: 'sk-test',
    );
    await ctrl.inspect(ctx);
    expect(container.read(assistantProvider).explanation?.translation, '你好');
    expect(container.read(assistantProvider).explanation?.role, '开场');
    expect(calls, 1);

    await ctrl.inspect(ctx);
    expect(calls, 1);
  });

  test('AssistantController persists and reloads settings securely', () async {
    final secrets = _FakeSecretStore();
    final kv = _FakeKeyValueStore();

    final first = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(secrets),
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    await first.read(assistantProvider.notifier).updateSettings(
          baseUrl: 'https://custom.example/v1',
          model: 'deepseek-reasoner',
          apiKey: 'sk-persisted',
        );
    first.dispose();

    final second = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(secrets),
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    addTearDown(second.dispose);
    await second.read(assistantProvider.notifier).loadSettingsIfNeeded();

    final reloaded = second.read(assistantProvider);
    expect(reloaded.baseUrl, 'https://custom.example/v1');
    expect(reloaded.model, 'deepseek-reasoner');
    expect(reloaded.apiKey, 'sk-persisted');
  });

  test('AssistantController does not overwrite early writes with stale load',
      () async {
    final secrets = _FakeSecretStore()..values['assistant.deepseek.apiKey'] = 'sk-old';
    final kv = _FakeKeyValueStore();

    final container = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(secrets),
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(assistantProvider.notifier);
    await ctrl.updateSettings(
      baseUrl: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
      apiKey: 'sk-new',
    );
    await ctrl.loadSettingsIfNeeded();

    expect(container.read(assistantProvider).apiKey, 'sk-new');
    expect(secrets.values['assistant.deepseek.apiKey'], 'sk-new');
  });

  test('ProjectHistoryController dedupes, caps at 10, and persists', () async {
    final kv = _FakeKeyValueStore();
    final container = ProviderContainer(
      overrides: [
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(projectHistoryProvider.notifier);
    for (var i = 0; i < 12; i++) {
      await ctrl.record('/tmp/doc-$i.tex');
    }
    await ctrl.record('/tmp/doc-5.tex');

    final history = container.read(projectHistoryProvider);
    expect(history.length, ProjectHistoryController.maxItems);
    expect(history.first, '/tmp/doc-5.tex');
    expect(history.where((p) => p == '/tmp/doc-5.tex').length, 1);

    await ctrl.remove('/tmp/doc-5.tex');
    expect(container.read(projectHistoryProvider).contains('/tmp/doc-5.tex'), isFalse);

    final second = ProviderContainer(
      overrides: [
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    addTearDown(second.dispose);
    await second.read(projectHistoryProvider.notifier).loadIfNeeded();
    expect(
      second.read(projectHistoryProvider).length,
      ProjectHistoryController.maxItems - 1,
    );

    await second.read(projectHistoryProvider.notifier).clear();
    expect(second.read(projectHistoryProvider), isEmpty);
  });

  test('standalone PDF reader preserves underlying unsaved .tex state', () async {
    final kv = _FakeKeyValueStore();
    final container = ProviderContainer(
      overrides: [
        latexCompilerProvider.overrideWithValue(_StubCompiler()),
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(workspaceProvider.notifier);
    final tabId = container.read(workspaceProvider).activeTabId;
    ctrl.updateSource(tabId, 'unsaved draft text');
    expect(container.read(workspaceProvider).activeTab.isDirty, isTrue);

    ctrl.openPdfReader(
      name: 'paper.pdf',
      path: '/tmp/paper.pdf',
    );
    final inReader = container.read(workspaceProvider).activeTab;
    expect(inReader.isPdfReaderMode, isTrue);
    expect(inReader.readerPdfName, 'paper.pdf');
    expect(inReader.document.sourceText, 'unsaved draft text');
    expect(inReader.isDirty, isTrue);
    expect(container.read(projectHistoryProvider).first, '/tmp/paper.pdf');

    ctrl.closePdfReader();
    final restored = container.read(workspaceProvider).activeTab;
    expect(restored.isPdfReaderMode, isFalse);
    expect(restored.document.sourceText, 'unsaved draft text');
    expect(restored.isDirty, isTrue);
  });

  test('AppSettingsController persists autoSaveEnabled', () async {
    final kv = _FakeKeyValueStore();
    final first = ProviderContainer(
      overrides: [keyValueStoreProvider.overrideWithValue(kv)],
    );
    await first.read(appSettingsProvider.notifier).setAutoSaveEnabled(true);
    expect(first.read(appSettingsProvider).autoSaveEnabled, isTrue);
    first.dispose();

    final second = ProviderContainer(
      overrides: [keyValueStoreProvider.overrideWithValue(kv)],
    );
    addTearDown(second.dispose);
    await second.read(appSettingsProvider.notifier).loadIfNeeded();
    expect(second.read(appSettingsProvider).autoSaveEnabled, isTrue);
  });

  test('AssistantController persists hoverEnabled and piPath', () async {
    final secrets = _FakeSecretStore();
    final kv = _FakeKeyValueStore();
    final first = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(secrets),
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    await first.read(assistantProvider.notifier).setHoverEnabled(false);
    await first.read(assistantProvider.notifier).setPiPath('/opt/homebrew/bin/pi');
    first.dispose();

    final second = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(secrets),
        keyValueStoreProvider.overrideWithValue(kv),
      ],
    );
    addTearDown(second.dispose);
    await second.read(assistantProvider.notifier).loadSettingsIfNeeded();
    expect(second.read(assistantProvider).hoverEnabled, isFalse);
    expect(second.read(assistantProvider).piPath, '/opt/homebrew/bin/pi');
  });

  test('LaTeXHighlightingController toggles line comments cleanly', () {
    final controller = LaTeXHighlightingController(
      text: '  alpha\nbeta\n\ngamma',
    );
    addTearDown(controller.dispose);

    // Select first two lines and comment.
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 12);
    controller.toggleLineComments();
    expect(controller.text, '%   alpha\n% beta\n\ngamma');

    // Toggle again on the same selection to uncomment.
    controller.toggleLineComments();
    expect(controller.text, '  alpha\nbeta\n\ngamma');
  });

  test('parseLatexOutline extracts headings and skips comments', () {
    const tex = r'''
\chapter{Intro}
% \section{Commented Out}
\section*{Unnumbered}
\subsection[Short]{Detailed Sub}
''';
    final outline = parseLatexOutline(tex);
    expect(outline.length, 3);
    expect(outline[0].level, 0);
    expect(outline[0].title, 'Intro');
    expect(outline[1].level, 1);
    expect(outline[1].title, 'Unnumbered');
    expect(outline[2].level, 2);
    expect(outline[2].title, 'Detailed Sub');
    expect(outline[2].lineNumber, 4);
  });

  test('countLatexWords counts CJK chars and English words outside comments', () {
    const tex = r'''
% \textbf{ignored comment words}
\section{你好 World}
Hello myleaf! 测试文本 2026。
''';
    // 你 好 World Hello myleaf 测 试 文 本 2026 = 10
    expect(countLatexWords(tex), 10);
  });

  test('PerformanceMonitorController detects stable, jitter, and leak risk', () {
    final t0 = DateTime(2026, 12, 31, 1, 0, 0);
    List<PerformanceSample> makeSamples(List<int> mbList) {
      return [
        for (var i = 0; i < mbList.length; i++)
          PerformanceSample(
            timestamp: t0.add(Duration(seconds: i * 2)),
            rssBytes: mbList[i] * 1048576,
          ),
      ];
    }

    final stable = PerformanceMonitorController.computeJitter(
      makeSamples([100, 101, 100, 102, 101, 100]),
    );
    expect(stable.status, MemoryJitterStatus.stable);

    final jitter = PerformanceMonitorController.computeJitter(
      makeSamples([100, 112, 101, 115, 102]),
    );
    expect(jitter.status, MemoryJitterStatus.jittering);
    expect(jitter.spikeCount, 2);

    // 10 samples rising +2 MB every 2s => +60 MB/min => suspected leak
    final leak = PerformanceMonitorController.computeJitter(
      makeSamples([100, 102, 104, 106, 108, 110, 112, 114, 116, 118]),
    );
    expect(leak.status, MemoryJitterStatus.suspectedLeak);
    expect(leak.driftBytesPerMinute, greaterThan(6 * 1048576));
  });

  test('parseUsedPackages and insertUsePackageDirective handle comments and duplicates', () {
    const tex = r'''
\documentclass{article}
% \usepackage{ignoredpkg}
\usepackage[utf8]{inputenc, fontenc}
\usepackage{amsmath, amssymb}
\begin{document}
Hi
\end{document}
''';
    final used = parseUsedPackages(tex);
    expect(used, containsAll(['inputenc', 'fontenc', 'amsmath', 'amssymb']));
    expect(used, isNot(contains('ignoredpkg')));

    // Duplicate skipped.
    expect(insertUsePackageDirective(tex, 'amsmath'), isNull);

    // New package inserted before \begin{document}.
    final updated = insertUsePackageDirective(tex, 'booktabs');
    expect(updated, contains('\\usepackage{booktabs}\n\\begin{document}'));
  });

  test('AppSettingsController persists tectonicBundleUrl', () async {
    final kv = _FakeKeyValueStore();
    final first = ProviderContainer(
      overrides: [keyValueStoreProvider.overrideWithValue(kv)],
    );
    await first
        .read(appSettingsProvider.notifier)
        .setTectonicBundleUrl('https://mirror.example/bundle.tar');
    first.dispose();

    final second = ProviderContainer(
      overrides: [keyValueStoreProvider.overrideWithValue(kv)],
    );
    addTearDown(second.dispose);
    await second.read(appSettingsProvider.notifier).loadIfNeeded();
    expect(
      second.read(appSettingsProvider).tectonicBundleUrl,
      'https://mirror.example/bundle.tar',
    );
  });
}

class _StubAssistantBackend implements AssistantBackend {
  final String Function() onComplete;
  const _StubAssistantBackend(this.onComplete);

  @override
  Future<String> complete({
    required String systemPrompt,
    required String userPrompt,
  }) async =>
      onComplete();
}
