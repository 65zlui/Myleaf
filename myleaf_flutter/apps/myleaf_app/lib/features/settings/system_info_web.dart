import 'system_info_service.dart';

Future<ToolStatusInfo> detectToolImpl({
  required String name,
  String? configuredPath,
  List<String> extraCandidates = const [],
}) async {
  return ToolStatusInfo(name: name, installed: false);
}

Future<CacheUsageInfo> inspectCacheUsageImpl() async {
  return const CacheUsageInfo(
    tectonicCacheBytes: 0,
    buildCacheBytes: 0,
    toolsDirectoryLabel: 'Remote / browser environment',
    currentRssBytes: null,
  );
}

Future<int> clearBuildCacheImpl() async => 0;

String platformLabelImpl() => 'Web / PWA';
