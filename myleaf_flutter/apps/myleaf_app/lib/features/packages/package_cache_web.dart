import 'package_cache_service.dart';

Future<TectonicCacheSnapshot> inspectTectonicCacheImpl() async {
  return const TectonicCacheSnapshot(
    cachePath: 'Remote / browser environment',
    totalBytes: 0,
    fileCount: 0,
    cachedPackageNames: {},
    supportedOnPlatform: false,
  );
}

Future<({bool success, String message})> prewarmPackageImpl(
  String packageName, {
  String? bundleUrl,
}) async {
  return (
    success: false,
    message: 'Package caching is managed by the remote compiler on Web.',
  );
}
