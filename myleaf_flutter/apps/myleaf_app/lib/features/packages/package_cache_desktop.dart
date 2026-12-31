import 'dart:io';

import 'package:path/path.dart' as p;

import '../settings/system_info_service.dart';
import 'package_cache_service.dart';

Future<TectonicCacheSnapshot> inspectTectonicCacheImpl() async {
  final home = Platform.environment['HOME'] ?? '';
  String cacheRoot = '';
  if (Platform.isMacOS && home.isNotEmpty) {
    cacheRoot = p.join(home, 'Library', 'Caches', 'Tectonic');
  } else if (Platform.isWindows) {
    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
    if (localAppData.isNotEmpty) {
      cacheRoot = p.join(localAppData, 'TectonicProject', 'Tectonic');
    }
  } else if (home.isNotEmpty) {
    cacheRoot = p.join(home, '.cache', 'Tectonic');
  }

  final cachedNames = <String>{};
  var totalBytes = 0;
  var fileCount = 0;

  if (cacheRoot.isNotEmpty) {
    final dir = Directory(cacheRoot);
    if (await dir.exists()) {
      try {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is! File) continue;
          fileCount++;
          try {
            totalBytes += await entity.length();
          } catch (_) {}
          final base = p.basename(entity.path);
          if (base.endsWith('.sty') || base.endsWith('.cls')) {
            cachedNames.add(base.substring(0, base.length - 4));
          }
        }
      } catch (_) {}
    }
  }

  return TectonicCacheSnapshot(
    cachePath: cacheRoot,
    totalBytes: totalBytes,
    fileCount: fileCount,
    cachedPackageNames: cachedNames,
    supportedOnPlatform: true,
  );
}

Future<({bool success, String message})> prewarmPackageImpl(
  String packageName, {
  String? bundleUrl,
}) async {
  final clean = packageName.trim();
  if (clean.isEmpty) {
    return (success: false, message: 'Package name is empty.');
  }

  final tectonic = await SystemInfoService.detectTectonic();
  if (!tectonic.installed || tectonic.path == null) {
    return (
      success: false,
      message: 'Tectonic is not installed on this device.',
    );
  }

  final workDir = await Directory.systemTemp.createTemp('myleaf-pkg-');
  final inputFile = File(p.join(workDir.path, 'probe.tex'));
  final source = '''
\\documentclass{article}
\\usepackage{$clean}
\\begin{document}
myleaf package cache probe
\\end{document}
''';

  try {
    await inputFile.writeAsString(source, flush: true);
    final cleanBundle = bundleUrl?.trim() ?? '';
    final result = await Process.run(
      tectonic.path!,
      [
        if (cleanBundle.isNotEmpty) ...['-b', cleanBundle],
        '--outdir',
        workDir.path,
        inputFile.path,
      ],
      workingDirectory: workDir.path,
    ).timeout(const Duration(seconds: 90));

    if (result.exitCode == 0) {
      return (
        success: true,
        message: 'Package "$clean" downloaded & cached in Tectonic.',
      );
    }

    final stderr = (result.stderr as String).trim();
    final stdout = (result.stdout as String).trim();
    final detail = stderr.isNotEmpty ? stderr : stdout;
    return (
      success: false,
      message: detail.isEmpty
          ? 'Failed to cache "$clean" (exit ${result.exitCode}).'
          : detail.split('\n').take(4).join('\n'),
    );
  } catch (e) {
    return (success: false, message: 'Pre-warm failed: $e');
  } finally {
    try {
      if (await workDir.exists()) await workDir.delete(recursive: true);
    } catch (_) {}
  }
}
