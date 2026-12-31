import 'system_info_web.dart'
    if (dart.library.io) 'system_info_desktop.dart';

class ToolStatusInfo {
  final String name;
  final bool installed;
  final String? path;
  final String? version;
  final int? sizeBytes;

  const ToolStatusInfo({
    required this.name,
    required this.installed,
    this.path,
    this.version,
    this.sizeBytes,
  });
}

class CacheUsageInfo {
  final int tectonicCacheBytes;
  final int buildCacheBytes;
  final String toolsDirectoryLabel;
  final int? currentRssBytes;

  const CacheUsageInfo({
    required this.tectonicCacheBytes,
    required this.buildCacheBytes,
    required this.toolsDirectoryLabel,
    this.currentRssBytes,
  });

  int get totalCacheBytes => tectonicCacheBytes + buildCacheBytes;
}

class SystemInfoService {
  static Future<ToolStatusInfo> detectTectonic() {
    return detectToolImpl(
      name: 'tectonic',
      extraCandidates: const [
        '/opt/homebrew/bin/tectonic',
        '/usr/local/bin/tectonic',
      ],
    );
  }

  static Future<ToolStatusInfo> detectPandoc() {
    return detectToolImpl(
      name: 'pandoc',
      extraCandidates: const [
        '/opt/homebrew/bin/pandoc',
        '/usr/local/bin/pandoc',
      ],
    );
  }

  static Future<ToolStatusInfo> detectPiCli({String? configuredPath}) {
    return detectToolImpl(
      name: 'pi',
      configuredPath: configuredPath,
      extraCandidates: const [
        '/opt/homebrew/bin/pi',
        '/usr/local/bin/pi',
      ],
    );
  }

  static Future<CacheUsageInfo> inspectCacheUsage() => inspectCacheUsageImpl();

  static Future<int> clearBuildCache() => clearBuildCacheImpl();

  static String platformLabel() => platformLabelImpl();

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }
}
