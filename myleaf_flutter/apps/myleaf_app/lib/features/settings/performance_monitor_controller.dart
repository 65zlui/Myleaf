import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'performance_probe_service.dart';

class PerformanceSample {
  final DateTime timestamp;
  final int rssBytes;
  final double? cpuPercent;
  final bool isIdle;

  const PerformanceSample({
    required this.timestamp,
    required this.rssBytes,
    this.cpuPercent,
    this.isIdle = false,
  });

  double get rssMB => rssBytes / 1048576.0;
}

enum MemoryJitterStatus {
  stable('Stable'),
  jittering('Jitter'),
  suspectedLeak('Leak Risk');

  final String label;
  const MemoryJitterStatus(this.label);
}

enum PressureLevel {
  normal('Normal'),
  elevated('Elevated'),
  critical('Critical');

  final String label;
  const PressureLevel(this.label);
}

class MemoryJitterMetrics {
  final int lastDeltaBytes;
  final int maxJumpBytes;
  final int windowRangeBytes;
  final int meanAbsDeltaBytes;
  final int spikeCount;
  final double driftBytesPerMinute;
  final MemoryJitterStatus status;

  const MemoryJitterMetrics({
    this.lastDeltaBytes = 0,
    this.maxJumpBytes = 0,
    this.windowRangeBytes = 0,
    this.meanAbsDeltaBytes = 0,
    this.spikeCount = 0,
    this.driftBytesPerMinute = 0,
    this.status = MemoryJitterStatus.stable,
  });
}

class PerformanceState {
  final List<PerformanceSample> history;
  final int currentRssBytes;
  final int peakRssBytes;
  final double? currentCpuPercent;
  final double peakCpuPercent;
  final MemoryJitterMetrics jitter;
  final PressureLevel memoryPressure;
  final PressureLevel cpuPressure;
  final Duration idleDuration;
  final Duration totalIdleDuration;
  final DateTime lastActivity;
  final bool isSampling;

  const PerformanceState({
    this.history = const [],
    this.currentRssBytes = 0,
    this.peakRssBytes = 0,
    this.currentCpuPercent,
    this.peakCpuPercent = 0,
    this.jitter = const MemoryJitterMetrics(),
    this.memoryPressure = PressureLevel.normal,
    this.cpuPressure = PressureLevel.normal,
    this.idleDuration = Duration.zero,
    this.totalIdleDuration = Duration.zero,
    required this.lastActivity,
    this.isSampling = false,
  });

  PerformanceState copyWith({
    List<PerformanceSample>? history,
    int? currentRssBytes,
    int? peakRssBytes,
    double? currentCpuPercent,
    double? peakCpuPercent,
    MemoryJitterMetrics? jitter,
    PressureLevel? memoryPressure,
    PressureLevel? cpuPressure,
    Duration? idleDuration,
    Duration? totalIdleDuration,
    DateTime? lastActivity,
    bool? isSampling,
  }) {
    return PerformanceState(
      history: history ?? this.history,
      currentRssBytes: currentRssBytes ?? this.currentRssBytes,
      peakRssBytes: peakRssBytes ?? this.peakRssBytes,
      currentCpuPercent: currentCpuPercent ?? this.currentCpuPercent,
      peakCpuPercent: peakCpuPercent ?? this.peakCpuPercent,
      jitter: jitter ?? this.jitter,
      memoryPressure: memoryPressure ?? this.memoryPressure,
      cpuPressure: cpuPressure ?? this.cpuPressure,
      idleDuration: idleDuration ?? this.idleDuration,
      totalIdleDuration: totalIdleDuration ?? this.totalIdleDuration,
      lastActivity: lastActivity ?? this.lastActivity,
      isSampling: isSampling ?? this.isSampling,
    );
  }
}

/// Cross-platform performance monitor mirroring native macOS `MemoryMonitor`,
/// extended with CPU pressure and user idle time tracking.
class PerformanceMonitorController extends Notifier<PerformanceState> {
  /// Jump threshold used to flag sudden allocation spikes (8 MB).
  static const int spikeThresholdBytes = 8 * 1048576;
  /// Recent sample window for jitter analysis (30 samples ≈ 1 minute at 2 s cadence).
  static const int jitterWindowSize = 30;
  /// Sustained upward drift threshold for flagging potential leaks (6 MB/min).
  static const double leakDriftThresholdBytesPerMinute = 6 * 1048576;
  /// Idle threshold after no pointer/keyboard activity.
  static const Duration idleThreshold = Duration(seconds: 10);
  static const Duration sampleInterval = Duration(seconds: 2);
  static const int maxHistoryCount = 900; // 30 minutes at 2 s cadence

  Timer? _timer;
  DateTime _lastRecordedActivity = DateTime.now();

  @override
  PerformanceState build() {
    final now = DateTime.now();
    _lastRecordedActivity = now;
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });
    return PerformanceState(lastActivity: now);
  }

  void start() {
    if (_timer != null) return;
    state = state.copyWith(isSampling: true);
    unawaited(sampleNow());
    _timer = Timer.periodic(sampleInterval, (_) => unawaited(sampleNow()));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    state = state.copyWith(isSampling: false);
  }

  /// Throttled user-activity ping called from pointer/keyboard listeners.
  void recordUserActivity([DateTime? now]) {
    final ts = now ?? DateTime.now();
    if (ts.difference(_lastRecordedActivity).inMilliseconds < 800) return;
    _lastRecordedActivity = ts;
    state = state.copyWith(
      lastActivity: ts,
      idleDuration: Duration.zero,
    );
  }

  Future<void> sampleNow() async {
    final reading = await PerformanceProbe.sample();
    final now = DateTime.now();
    final idle = now.difference(_lastRecordedActivity);
    final isIdle = idle >= idleThreshold;

    final nextHistory = List<PerformanceSample>.from(state.history);
    if (reading.rssBytes > 0 || reading.cpuPercent != null) {
      nextHistory.add(PerformanceSample(
        timestamp: now,
        rssBytes: reading.rssBytes,
        cpuPercent: reading.cpuPercent,
        isIdle: isIdle,
      ));
      if (nextHistory.length > maxHistoryCount) {
        nextHistory.removeRange(0, nextHistory.length - maxHistoryCount);
      }
    }

    final window = nextHistory.length > jitterWindowSize
        ? nextHistory.sublist(nextHistory.length - jitterWindowSize)
        : nextHistory;
    final jitter = computeJitter(window);

    final nextRss = reading.rssBytes > 0 ? reading.rssBytes : state.currentRssBytes;
    final nextPeakRss = nextRss > state.peakRssBytes ? nextRss : state.peakRssBytes;
    final nextCpu = reading.cpuPercent;
    final nextPeakCpu = (nextCpu != null && nextCpu > state.peakCpuPercent)
        ? nextCpu
        : state.peakCpuPercent;

    state = state.copyWith(
      history: nextHistory,
      currentRssBytes: nextRss,
      peakRssBytes: nextPeakRss,
      currentCpuPercent: nextCpu,
      peakCpuPercent: nextPeakCpu,
      jitter: jitter,
      memoryPressure: classifyMemoryPressure(nextRss),
      cpuPressure: classifyCpuPressure(nextCpu),
      idleDuration: idle,
      totalIdleDuration: isIdle
          ? state.totalIdleDuration + sampleInterval
          : state.totalIdleDuration,
    );
  }

  void reset() {
    final now = DateTime.now();
    _lastRecordedActivity = now;
    state = PerformanceState(
      lastActivity: now,
      isSampling: _timer != null,
    );
  }

  static PressureLevel classifyMemoryPressure(int rssBytes) {
    final mb = rssBytes / 1048576.0;
    if (mb >= 450) return PressureLevel.critical;
    if (mb >= 260) return PressureLevel.elevated;
    return PressureLevel.normal;
  }

  static PressureLevel classifyCpuPressure(double? cpuPercent) {
    if (cpuPercent == null) return PressureLevel.normal;
    if (cpuPercent >= 80) return PressureLevel.critical;
    if (cpuPercent >= 35) return PressureLevel.elevated;
    return PressureLevel.normal;
  }

  /// Computes sample-to-sample jitter, spike count, range, and leak drift slope.
  static MemoryJitterMetrics computeJitter(
    List<PerformanceSample> samples, {
    int spikeThreshold = spikeThresholdBytes,
    double leakDriftThreshold = leakDriftThresholdBytesPerMinute,
  }) {
    final valid = samples.where((s) => s.rssBytes > 0).toList();
    if (valid.length < 2) return const MemoryJitterMetrics();

    var minRss = valid.first.rssBytes;
    var maxRss = valid.first.rssBytes;
    var sumAbsDelta = 0;
    var maxJump = 0;
    var spikeCount = 0;
    var lastDelta = 0;
    var risingPairs = 0;

    for (var i = 0; i < valid.length; i++) {
      final rss = valid[i].rssBytes;
      if (rss < minRss) minRss = rss;
      if (rss > maxRss) maxRss = rss;

      if (i > 0) {
        final prev = valid[i - 1].rssBytes;
        final delta = rss - prev;
        lastDelta = delta;
        final absDelta = delta.abs();
        sumAbsDelta += absDelta;
        if (delta > 0) {
          risingPairs++;
          if (delta > maxJump) maxJump = delta;
          if (delta >= spikeThreshold) spikeCount++;
        }
      }
    }

    final pairCount = valid.length - 1;
    final meanAbsDelta = sumAbsDelta ~/ pairCount;
    final windowRange = maxRss - minRss;

    final elapsedSeconds =
        valid.last.timestamp.difference(valid.first.timestamp).inMilliseconds / 1000.0;
    final netDelta = (valid.last.rssBytes - valid.first.rssBytes).toDouble();
    final driftPerMinute =
        elapsedSeconds > 0 ? (netDelta / elapsedSeconds) * 60.0 : 0.0;

    final risingRatio = risingPairs / pairCount;
    final MemoryJitterStatus status;
    if (valid.length >= 10 &&
        driftPerMinute >= leakDriftThreshold &&
        risingRatio >= 0.7) {
      status = MemoryJitterStatus.suspectedLeak;
    } else if (spikeCount >= 2 || meanAbsDelta >= spikeThreshold ~/ 2) {
      status = MemoryJitterStatus.jittering;
    } else {
      status = MemoryJitterStatus.stable;
    }

    return MemoryJitterMetrics(
      lastDeltaBytes: lastDelta,
      maxJumpBytes: maxJump,
      windowRangeBytes: windowRange,
      meanAbsDeltaBytes: meanAbsDelta,
      spikeCount: spikeCount,
      driftBytesPerMinute: driftPerMinute,
      status: status,
    );
  }
}

final performanceMonitorProvider =
    NotifierProvider<PerformanceMonitorController, PerformanceState>(
  PerformanceMonitorController.new,
);
