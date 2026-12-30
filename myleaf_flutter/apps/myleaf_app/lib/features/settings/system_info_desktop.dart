import 'dart:io';

import 'system_info_service.dart';

Future<ToolStatusInfo> detectToolImpl({
  required String name,
  String? configuredPath,
  List<String> extraCandidates = const [],
}) async {
  try {
    final trimmed = configuredPath?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      final f = File(trimmed);
      if (await f.exists()) {
        final version = await _queryVersion(trimmed);
        final size = await f.length();
        return ToolStatusInfo(
          name: name,
          installed: true,
          path: trimmed,
          version: version,
          sizeBytes: size,
        );
      }
      return ToolStatusInfo(name: name, installed: false);
    }

    for (final candidate in extraCandidates) {
      final f = File(candidate);
      if (await f.exists()) {
        final version = await _queryVersion(candidate);
        final size = await f.length();
        return ToolStatusInfo(
          name: name,
          installed: true,
          path: candidate,
          version: version,
          sizeBytes: size,
        );
      }
    }

    final whichResult = await Process.run('which', [name])
        .timeout(const Duration(seconds: 3));
    if (whichResult.exitCode == 0) {
      final path = (whichResult.stdout as String).trim().split('\n').first.trim();
      if (path.isNotEmpty && await File(path).exists()) {
        final version = await _queryVersion(path);
        final size = await File(path).length();
        return ToolStatusInfo(
          name: name,
          installed: true,
          path: path,
          version: version,
          sizeBytes: size,
        );
      }
    }
  } catch (_) {
    // Best-effort tool detection.
  }
  return ToolStatusInfo(name: name, installed: false);
}

Future<String?> _queryVersion(String executable) async {
  try {
    final result = await Process.run(executable, ['--version'])
        .timeout(const Duration(seconds: 3));
    final out = ((result.stdout as String).trim().isNotEmpty
            ? (result.stdout as String)
            : (result.stderr as String))
        .trim();
    if (out.isEmpty) return null;
    return out.split('\n').first.trim();
  } catch (_) {
    return null;
  }
}

Future<CacheUsageInfo> inspectCacheUsageImpl() async {
  final home = Platform.environment['HOME'] ?? '';
  int tectonicCacheBytes = 0;
  int buildCacheBytes = 0;
  String toolsDir = '';

  if (Platform.isMacOS && home.isNotEmpty) {
    tectonicCacheBytes = await _directorySize('$home/Library/Caches/Tectonic');
    buildCacheBytes = await _directorySize('$home/Library/Caches/myleaf/builds');
    toolsDir = '~/Library/Application Support/myleaf/bin/';
  } else if (Platform.isWindows) {
    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
    if (localAppData.isNotEmpty) {
      tectonicCacheBytes = await _directorySize('$localAppData\\TectonicProject\\Tectonic');
      buildCacheBytes = await _directorySize('$localAppData\\myleaf\\builds');
      toolsDir = '$localAppData\\myleaf\\bin\\';
    }
  } else if (home.isNotEmpty) {
    tectonicCacheBytes = await _directorySize('$home/.cache/Tectonic');
    buildCacheBytes = await _directorySize('$home/.cache/myleaf/builds');
    toolsDir = '~/.local/share/myleaf/bin/';
  }

  return CacheUsageInfo(
    tectonicCacheBytes: tectonicCacheBytes,
    buildCacheBytes: buildCacheBytes,
    toolsDirectoryLabel: toolsDir,
    currentRssBytes: ProcessInfo.currentRss,
  );
}

Future<int> _directorySize(String path) async {
  final dir = Directory(path);
  if (!await dir.exists()) return 0;
  var total = 0;
  try {
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
  } catch (_) {}
  return total;
}

String platformLabelImpl() {
  return '${Platform.operatingSystem} (${Platform.version.split(' ').first})';
}
