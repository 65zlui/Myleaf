import 'performance_probe_web.dart'
    if (dart.library.io) 'performance_probe_desktop.dart';

class PerformanceProbe {
  static Future<({int rssBytes, double? cpuPercent})> sample() =>
      sampleProcessImpl();
}
