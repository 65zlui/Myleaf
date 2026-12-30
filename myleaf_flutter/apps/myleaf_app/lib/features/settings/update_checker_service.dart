import 'update_checker_web.dart'
    if (dart.library.io) 'update_checker_desktop.dart';

class LatestReleaseInfo {
  final String version;
  final String tag;
  final String url;
  final String notes;

  const LatestReleaseInfo({
    required this.version,
    required this.tag,
    required this.url,
    required this.notes,
  });
}

class UpdateCheckerService {
  static Future<LatestReleaseInfo?> fetchLatestRelease() =>
      fetchLatestReleaseImpl();
}
