import 'dart:io';

Future<({int rssBytes, double? cpuPercent})> sampleProcessImpl() async {
  final rss = ProcessInfo.currentRss;
  double? cpu;
  try {
    if (Platform.isMacOS || Platform.isLinux) {
      final res = await Process.run('ps', ['-o', '%cpu=', '-p', '$pid'])
          .timeout(const Duration(seconds: 1));
      if (res.exitCode == 0) {
        cpu = double.tryParse((res.stdout as String).trim());
      }
    }
  } catch (_) {
    cpu = null;
  }
  return (rssBytes: rss, cpuPercent: cpu);
}
