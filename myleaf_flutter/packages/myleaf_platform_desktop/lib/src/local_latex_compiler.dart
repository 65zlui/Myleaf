import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:myleaf_core/myleaf_core.dart';
import 'package:path/path.dart' as p;

/// Local desktop LaTeX compiler optimized for speed and reliability:
/// - In-memory resolved Tectonic binary path (no repeated filesystem probes)
/// - Instant result cache when source/documentPath/encoding are unchanged and PDF exists
/// - Offline-first Tectonic pass (`--only-cached`) with accurate online fallback
///   (matches missing `.cls`/`.sty`/`.clo` files so `ctexart` etc. self-heal)
/// - Persistent per-document build cache (`--keep-intermediates`)
/// - Smart single-pass (`--reruns 0`) on warm builds without changed refs/bib/TOC
/// - Drained log file redirection (no truncated logs or pipe deadlocks)
class LocalLaTeXCompiler implements LaTeXCompiler {
  final AppPaths paths;
  final Duration timeout;
  static const int _maxCachedTempPdfs = 10;

  String? _cachedTectonicPath;
  String? _lastCompileKey;
  String? _lastCompilePdfPath;
  String? _lastCompileLog;
  Map<String, String>? _cachedFontFallbacks;

  /// Tracks per-document structural signature (refs/bib/toc/documentclass)
  /// so unchanged-structure warm rebuilds can safely use `--reruns 0`.
  final Map<String, String> _warmStructureSignatures = {};

  LocalLaTeXCompiler({
    required this.paths,
    this.timeout = const Duration(minutes: 5),
  });

  @override
  Future<String?> detectEngineVersion() async {
    final exe = _findTectonicExecutable();
    if (exe == null) return null;
    try {
      final result = await Process.run(exe, ['--version']).timeout(
        const Duration(seconds: 10),
      );
      final line = '${result.stdout}\n${result.stderr}'.trim().split('\n').first;
      return line.isEmpty ? null : line;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<CompilationResult> compile({
    required String source,
    String? documentPath,
    TextFileEncoding encoding = TextFileEncoding.utf8,
    String? bundleUrl,
  }) async {
    final stopwatch = Stopwatch()..start();
    final exe = _findTectonicExecutable();
    if (exe == null) {
      return CompilationResult.failure(
        errorMessage: 'No Tectonic engine found.',
        log: '',
        timings: CompilationTimings(total: stopwatch.elapsed),
      );
    }

    final isSavedDoc = documentPath != null && documentPath.isNotEmpty;
    final fontFallbacks = _resolveMissingFontFallbacks();
    final preflight = LaTeXPreflight.prepareForTectonic(
      source,
      fontFallbacks: fontFallbacks,
    );
    final effectiveSource = preflight.source;
    final preflightHeader = preflight.formatLogHeader();

    final cleanBundle = bundleUrl?.trim() ?? '';
    final compileKey = '${isSavedDoc ? p.normalize(documentPath) : 'draft'}\u001F'
        '${encoding.name}\u001F$cleanBundle\u001F${_stableHash(effectiveSource)}';

    // Instant cache hit if the exact same source already produced a live PDF.
    if (_lastCompileKey == compileKey &&
        _lastCompilePdfPath != null &&
        await File(_lastCompilePdfPath!).exists()) {
      return CompilationResult.success(
        pdfPath: _lastCompilePdfPath!,
        log: _lastCompileLog ?? preflightHeader,
        timings: CompilationTimings(
          engine: Duration.zero,
          total: stopwatch.elapsed,
        ),
      );
    }

    final workDir = await Directory.systemTemp.createTemp('myleaf-build-');
    final docHash = isSavedDoc
        ? _stableHash(p.normalize(documentPath))
        : _stableHash(effectiveSource);
    final outDir = isSavedDoc
        ? Directory(p.join(paths.buildCacheDir, docHash))
        : Directory(paths.pdfCacheDir);
    await outDir.create(recursive: true);

    final baseName = isSavedDoc
        ? 'myleaf-compile-${docHash.substring(0, 8)}'
        : 'myleaf-draft-${docHash.substring(0, 8)}';
    final inputFile = File(p.join(
      isSavedDoc ? p.dirname(documentPath) : workDir.path,
      '$baseName.tex',
    ));

    try {
      if (encoding == TextFileEncoding.latin1) {
        await inputFile.writeAsBytes(latin1.encode(effectiveSource), flush: true);
      } else {
        await inputFile.writeAsString(effectiveSource, encoding: utf8, flush: true);
      }

      final structureSig = _extractStructureSignature(effectiveSource);
      final canUseSinglePass = isSavedDoc &&
          _warmStructureSignatures[docHash] == structureSig &&
          await File(p.join(outDir.path, '$baseName.aux')).exists();

      final logFile = File(p.join(workDir.path, 'build.log'));
      final baseArgs = [
        '--only-cached',
        if (cleanBundle.isNotEmpty) ...['-b', cleanBundle],
        '--outdir',
        outDir.path,
        '--keep-logs',
        if (isSavedDoc) '--keep-intermediates',
        if (canUseSinglePass) ...['--reruns', '0'],
        inputFile.path,
      ];

      final engineStart = stopwatch.elapsed;
      var exitCode = await _runWithLogFile(
        executable: exe,
        arguments: baseArgs,
        workingDirectory: inputFile.parent.path,
        logFile: logFile,
      );
      var log = await _readLogTail(logFile);

      if (exitCode != 0 && _shouldRetryOnline(log)) {
        final onlineArgs = baseArgs.where((a) => a != '--only-cached').toList();
        exitCode = await _runWithLogFile(
          executable: exe,
          arguments: onlineArgs,
          workingDirectory: inputFile.parent.path,
          logFile: logFile,
        );
        log = await _readLogTail(logFile);
      }
      final engineElapsed = stopwatch.elapsed - engineStart;
      final fullLog = preflightHeader.isEmpty
          ? log
          : (log.isEmpty ? preflightHeader : '$preflightHeader\n\n$log');

      try {
        if (await inputFile.exists()) await inputFile.delete();
      } catch (_) {}

      if (exitCode != 0) {
        return CompilationResult.failure(
          errorMessage: fullLog.isEmpty ? 'Compilation failed ($exitCode).' : fullLog,
          log: fullLog,
          timings: CompilationTimings(engine: engineElapsed, total: stopwatch.elapsed),
        );
      }

      final pdfPath = p.join(outDir.path, '$baseName.pdf');
      if (!await File(pdfPath).exists()) {
        return CompilationResult.failure(
          errorMessage: 'Compilation succeeded but no PDF was generated.',
          log: fullLog,
          timings: CompilationTimings(engine: engineElapsed, total: stopwatch.elapsed),
        );
      }

      if (isSavedDoc) {
        _warmStructureSignatures[docHash] = structureSig;
      } else {
        unawaited(_pruneTempPdfs(outDir, keepPath: pdfPath));
      }

      _lastCompileKey = compileKey;
      _lastCompilePdfPath = pdfPath;
      _lastCompileLog = fullLog;

      return CompilationResult.success(
        pdfPath: pdfPath,
        log: fullLog,
        timings: CompilationTimings(engine: engineElapsed, total: stopwatch.elapsed),
      );
    } finally {
      try {
        if (await workDir.exists()) await workDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  String? _findTectonicExecutable() {
    if (_cachedTectonicPath != null && File(_cachedTectonicPath!).existsSync()) {
      return _cachedTectonicPath;
    }
    final binary = Platform.isWindows ? 'tectonic.exe' : 'tectonic';
    final candidates = [
      p.join(paths.managedBinDir, binary),
      if (Platform.isMacOS) '/opt/homebrew/bin/tectonic',
      if (Platform.isMacOS || Platform.isLinux) '/usr/local/bin/tectonic',
    ];
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) {
        _cachedTectonicPath = candidate;
        return candidate;
      }
    }
    _cachedTectonicPath = null;
    return null;
  }

  Future<int> _runWithLogFile({
    required String executable,
    required List<String> arguments,
    required String workingDirectory,
    required File logFile,
  }) async {
    final process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
    );
    final sink = logFile.openWrite();
    final outDone = Completer<void>();
    final errDone = Completer<void>();

    final outSub = process.stdout.listen(
      sink.add,
      onDone: () {
        if (!outDone.isCompleted) outDone.complete();
      },
      onError: (_) {
        if (!outDone.isCompleted) outDone.complete();
      },
    );
    final errSub = process.stderr.listen(
      sink.add,
      onDone: () {
        if (!errDone.isCompleted) errDone.complete();
      },
      onError: (_) {
        if (!errDone.isCompleted) errDone.complete();
      },
    );

    try {
      final exitCode = await process.exitCode.timeout(timeout, onTimeout: () {
        process.kill(ProcessSignal.sigterm);
        Future<void>.delayed(const Duration(seconds: 1), () {
          process.kill(ProcessSignal.sigkill);
        });
        return -1;
      });
      await Future.wait([outDone.future, errDone.future])
          .timeout(const Duration(seconds: 2), onTimeout: () => const []);
      await sink.flush();
      return exitCode;
    } finally {
      await outSub.cancel();
      await errSub.cancel();
      await sink.close();
    }
  }

  Future<void> _pruneTempPdfs(Directory dir, {required String keepPath}) async {
    try {
      final files = <File>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.pdf')) {
          files.add(entity);
        }
      }
      if (files.length <= _maxCachedTempPdfs) return;
      final stats = await Future.wait(
        files.map((f) async => (file: f, mtime: (await f.stat()).modified)),
      );
      stats.sort((a, b) => b.mtime.compareTo(a.mtime));
      for (final entry in stats.skip(_maxCachedTempPdfs)) {
        if (entry.file.path == keepPath) continue;
        try {
          await entry.file.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<String> _readLogTail(File file, {int maxBytes = 200000}) async {
    if (!await file.exists()) return '';
    final length = await file.length();
    if (length == 0) return '';
    if (length <= maxBytes) {
      return (await file.readAsString(encoding: latin1)).trim();
    }
    final raf = await file.open();
    try {
      await raf.setPosition(length - maxBytes);
      final slice = await raf.read(maxBytes);
      return utf8.decode(slice, allowMalformed: true).trim();
    } finally {
      await raf.close();
    }
  }

  bool _shouldRetryOnline(String log) {
    final lowered = log.toLowerCase();
    return lowered.contains('only-cached') ||
        lowered.contains('only cached') ||
        lowered.contains('not found') ||
        lowered.contains('cannot download') ||
        lowered.contains('offline') ||
        lowered.contains('network') ||
        lowered.contains('bundle');
  }

  /// Captures directives that can require a second TeX pass when changed.
  String _extractStructureSignature(String source) {
    final matches = RegExp(
      r'\\(documentclass|usepackage|label|ref|eqref|pageref|cite|citep|citet|bibliography|addbibresource|tableofcontents|listoffigures|listoftables|input|include)\b[^\n]*',
    ).allMatches(source);
    return _stableHash(matches.map((m) => m.group(0)).join('\n'));
  }

  Map<String, String> _resolveMissingFontFallbacks() {
    if (_cachedFontFallbacks != null) return _cachedFontFallbacks!;

    final candidates = Platform.isMacOS
        ? LaTeXPreflight.defaultMacOSFontFallbacks
        : (Platform.isWindows
            ? LaTeXPreflight.defaultWindowsFontFallbacks
            : const <String, String>{});
    if (candidates.isEmpty) {
      return _cachedFontFallbacks = const {};
    }

    // Collect installed font filenames (lowercased, stripped of spaces/hyphens)
    // so we only remap fonts that are actually absent on this machine.
    final installedTokens = <String>{};
    final fontDirs = Platform.isMacOS
        ? [
            '/System/Library/Fonts',
            '/System/Library/Fonts/Supplemental',
            '/Library/Fonts',
            p.join(Platform.environment['HOME'] ?? '', 'Library', 'Fonts'),
          ]
        : [
            p.join(Platform.environment['WINDIR'] ?? r'C:\Windows', 'Fonts'),
          ];

    for (final dirPath in fontDirs) {
      if (dirPath.isEmpty) continue;
      final dir = Directory(dirPath);
      if (!dir.existsSync()) continue;
      try {
        for (final entry in dir.listSync(followLinks: false)) {
          final name = p
              .basenameWithoutExtension(entry.path)
              .toLowerCase()
              .replaceAll(RegExp(r'[\s\-_]+'), '');
          if (name.isNotEmpty) installedTokens.add(name);
        }
      } catch (_) {}
    }

    bool isLikelyInstalled(String family) {
      final key = family.toLowerCase().replaceAll(RegExp(r'[\s\-_]+'), '');
      for (final token in installedTokens) {
        if (token == key ||
            token == '${key}regular' ||
            token == '${key}bold' ||
            token == '${key}italic' ||
            token == '${key}variable') {
          return true;
        }
      }
      return false;
    }

    final active = <String, String>{};
    for (final entry in candidates.entries) {
      if (!isLikelyInstalled(entry.key)) {
        active[entry.key] = entry.value;
      }
    }
    return _cachedFontFallbacks = active;
  }

  String _stableHash(String input) {
    var hash = 0xcbf29ce484222325;
    for (final byte in input.codeUnits) {
      hash ^= byte;
      hash = (hash * 0x100000001b3) & 0xffffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}
