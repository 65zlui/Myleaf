import 'package_cache_web.dart'
    if (dart.library.io) 'package_cache_desktop.dart';

class TectonicCacheSnapshot {
  final String cachePath;
  final int totalBytes;
  final int fileCount;
  final Set<String> cachedPackageNames;
  final bool supportedOnPlatform;

  const TectonicCacheSnapshot({
    required this.cachePath,
    required this.totalBytes,
    required this.fileCount,
    required this.cachedPackageNames,
    required this.supportedOnPlatform,
  });
}

class PackageCacheService {
  static Future<TectonicCacheSnapshot> inspectCache() =>
      inspectTectonicCacheImpl();

  static Future<({bool success, String message})> prewarmPackage(
    String packageName, {
    String? bundleUrl,
  }) =>
      prewarmPackageImpl(packageName, bundleUrl: bundleUrl);
}
