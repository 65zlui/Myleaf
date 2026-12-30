import 'dart:async';
import 'dart:io';

import 'package:myleaf_core/myleaf_core.dart';
import 'package:path/path.dart' as p;

/// Local desktop LaTeX compiler mirroring the native macOS optimizations:
/// - Offline-first Tectonic pass (`--only-cached`) with automatic online fallback
/// - Persistent per-document build cache (`--keep-intermediates`)
/// - Log file redirection (avoids stdout/stderr pipe deadlocks) & timeout kill
class LocalLaTeXCompiler implements LaTeXCompiler {
  final AppPaths paths;
  final Duration timeout;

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

    final workDir = await Directory.systemTemp.createTemp('myleaf-build-');
    final outDir = documentPath != null
        ? Directory(p.join(paths.buildCacheDir, _stableHash(p.normalize(documentPath))))
        : Directory(p.join(workDir.path, 'output'));
    await outDir.create(recursive: true);

    try {
      final inputFile = File(p.join(
        documentPath != null ? p.dirname(documentPath) : workDir.path,
        documentPath != null
            ? 'myleaf-compile-${DateTime.now().microsecondsSinceEpoch}.tex'
            : 'document.tex',
      ));
      await inputFile.writeAsString(source);

      final logFile = File(p.join(workDir.path, 'build.log'));
      final baseArgs = [
        '--only-cached',
        '--outdir',
        outDir.path,
        '--keep-logs',
        if (documentPath != null) '--keep-intermediates',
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

      try {
        if (await inputFile.exists()) await inputFile.delete();
      } catch (_) {}

      if (exitCode != 0) {
        return CompilationResult.failure(
          errorMessage: log.isEmpty ? 'Compilation failed ($exitCode).' : log,
          log: log,
          timings: CompilationTimings(engine: engineElapsed, total: stopwatch.elapsed),
        );
      }

      final pdfPath = p.join(
        outDir.path,
        '${p.basenameWithoutExtension(inputFile.path)}.pdf',
      );
      if (!await File(pdfPath).exists()) {
        return CompilationResult.failure(
          errorMessage: 'Compilation succeeded but no PDF was generated.',
          log: log,
          timings: CompilationTimings(engine: engineElapsed, total: stopwatch.elapsed),
        );
      }

      return CompilationResult.success(
        pdfPath: pdfPath,
        log: log,
        timings: CompilationTimings(engine: engineElapsed, total: stopwatch.elapsed),
      );
    } finally {
      try {
        if (await workDir.exists()) await workDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  String? _findTectonicExecutable() {
    final binary = Platform.isWindows ? 'tectonic.exe' : 'tectonic';
    final candidates = [
      p.join(paths.managedBinDir, binary),
      if (Platform.isMacOS) '/opt/homebrew/bin/tectonic',
      if (Platform.isMacOS || Platform.isLinux) '/usr/local/bin/tectonic',
    ];
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) return candidate;
    }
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
    final outSub = process.stdout.listen(sink.add);
    final errSub = process.stderr.listen(sink.add);

    try {
      return await process.exitCode.timeout(timeout, onTimeout: () {
        process.kill(ProcessSignal.sigterm);
        Future<void>.delayed(const Duration(seconds: 1), () {
          process.kill(ProcessSignal.sigkill);
        });
        return -1;
      });
    } finally {
      await outSub.cancel();
      await errSub.cancel();
      await sink.close();
    }
  }

  Future<String> _readLogTail(File file, {int maxBytes = 200000}) async {
    if (!await file.exists()) return '';
    final bytes = await file.readAsBytes();
    final slice = bytes.length > maxBytes ? bytes.sublist(bytes.length - maxBytes) : bytes;
    return String.fromCharCodes(slice).trim();
  }

  bool _shouldRetryOnline(String log) {
    final lowered = log.toLowerCase();
    return lowered.contains('only-cached') ||
        lowered.contains('only cached') ||
        lowered.contains('not found in cache') ||
        lowered.contains('cannot download') ||
        lowered.contains('bundle');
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
