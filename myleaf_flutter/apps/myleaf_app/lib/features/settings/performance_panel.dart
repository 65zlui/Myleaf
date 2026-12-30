import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../workspace/workspace_controller.dart';
import 'performance_monitor_controller.dart';
import 'system_info_service.dart';

enum _MetricWindow {
  oneMinute('1m', Duration(minutes: 1)),
  fiveMinutes('5m', Duration(minutes: 5)),
  fifteenMinutes('15m', Duration(minutes: 15)),
  thirtyMinutes('30m', Duration(minutes: 30));

  final String label;
  final Duration duration;
  const _MetricWindow(this.label, this.duration);
}

/// Visual Performance panel mirroring native macOS `PerformancePanel`:
/// Memory Pressure, CPU Pressure, Memory Leak Drift, Memory Jitter, and Idle Time.
class PerformancePanel extends ConsumerStatefulWidget {
  final int buildCacheBytes;
  final VoidCallback onRefreshCache;

  const PerformancePanel({
    super.key,
    required this.buildCacheBytes,
    required this.onRefreshCache,
  });

  @override
  ConsumerState<PerformancePanel> createState() => _PerformancePanelState();
}

class _PerformancePanelState extends ConsumerState<PerformancePanel> {
  _MetricWindow _window = _MetricWindow.fiveMinutes;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      ref.read(performanceMonitorProvider.notifier).start();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final perf = ref.watch(performanceMonitorProvider);
    final monitor = ref.read(performanceMonitorProvider.notifier);
    final workspace = ref.watch(workspaceProvider);
    final active = workspace.activeTab;
    final timings = active.lastTimings;

    final cutoff = DateTime.now().subtract(_window.duration);
    final visible = perf.history.where((s) => !s.timestamp.isBefore(cutoff)).toList();
    final memValues = visible.where((s) => s.rssBytes > 0).map((s) => s.rssMB).toList();
    final cpuValues = visible
        .where((s) => s.cpuPercent != null)
        .map((s) => s.cpuPercent!)
        .toList();

    final isIdle = perf.idleDuration >= PerformanceMonitorController.idleThreshold;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Header + window picker + quick actions
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.monitor_heart_outlined, size: 17, color: scheme.primary),
                const SizedBox(width: 6),
                Text(
                  'Live Diagnostics',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<_MetricWindow>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  segments: [
                    for (final w in _MetricWindow.values)
                      ButtonSegment(value: w, label: Text(w.label, style: const TextStyle(fontSize: 11))),
                  ],
                  selected: {_window},
                  onSelectionChanged: (next) {
                    setState(() => _window = next.first);
                  },
                ),
                TextButton.icon(
                  onPressed: monitor.sampleNow,
                  icon: const Icon(Icons.refresh, size: 15),
                  label: const Text('Sample'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 5-Indicator Health Strip
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _StatusBadge(
              label: 'Mem Pressure',
              value: perf.memoryPressure.label,
              color: _pressureColor(perf.memoryPressure),
            ),
            _StatusBadge(
              label: 'CPU Pressure',
              value: perf.cpuPressure.label,
              color: _pressureColor(perf.cpuPressure),
            ),
            _StatusBadge(
              label: 'Leak / Jitter',
              value: perf.jitter.status.label,
              color: _jitterColor(perf.jitter.status),
            ),
            _StatusBadge(
              label: 'Idle State',
              value: isIdle ? 'Idle (${_formatDuration(perf.idleDuration)})' : 'Active',
              color: isIdle ? Colors.blueGrey : Colors.green,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Memory Pressure + Jitter + Leak Chart Card
        _PanelCard(
          scheme: scheme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.memory, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'Memory (RSS, Jitter & Leak Drift)',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _MetricTile(
                    title: 'Current',
                    value: perf.currentRssBytes > 0
                        ? SystemInfoService.formatBytes(perf.currentRssBytes)
                        : 'N/A',
                    color: Colors.blue,
                  ),
                  _MetricTile(
                    title: 'Peak',
                    value: perf.peakRssBytes > 0
                        ? SystemInfoService.formatBytes(perf.peakRssBytes)
                        : 'N/A',
                    color: Colors.orange,
                  ),
                  _MetricTile(
                    title: 'Last Δ',
                    value: _formatSignedBytes(perf.jitter.lastDeltaBytes),
                    color: _deltaColor(perf.jitter.lastDeltaBytes),
                  ),
                  _MetricTile(
                    title: '1m Range',
                    value: SystemInfoService.formatBytes(perf.jitter.windowRangeBytes),
                    color: scheme.onSurface,
                  ),
                  _MetricTile(
                    title: 'Avg Jitter',
                    value: SystemInfoService.formatBytes(perf.jitter.meanAbsDeltaBytes),
                    color: scheme.onSurface,
                  ),
                  _MetricTile(
                    title: 'Spikes',
                    value: '${perf.jitter.spikeCount}',
                    color: perf.jitter.spikeCount > 0 ? Colors.orange : scheme.onSurface,
                  ),
                  _MetricTile(
                    title: 'Leak Drift',
                    value: '${(perf.jitter.driftBytesPerMinute / 1048576).toStringAsFixed(1)} MB/m',
                    color: perf.jitter.status == MemoryJitterStatus.suspectedLeak
                        ? Colors.red
                        : scheme.onSurface,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SparklineChart(
                values: memValues,
                unit: 'MB',
                lineColor: Colors.blue,
                emptyLabel: 'Collecting memory samples (every 2s)…',
                height: 140,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // CPU Pressure Chart Card
        _PanelCard(
          scheme: scheme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.speed, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'CPU Pressure',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _MetricTile(
                    title: 'Current CPU',
                    value: perf.currentCpuPercent != null
                        ? '${perf.currentCpuPercent!.toStringAsFixed(1)}%'
                        : 'N/A',
                    color: _pressureColor(perf.cpuPressure),
                  ),
                  _MetricTile(
                    title: 'Peak CPU',
                    value: perf.peakCpuPercent > 0
                        ? '${perf.peakCpuPercent.toStringAsFixed(1)}%'
                        : 'N/A',
                    color: Colors.deepOrange,
                  ),
                  _MetricTile(
                    title: 'Idle Now',
                    value: _formatDuration(perf.idleDuration),
                    color: isIdle ? Colors.blueGrey : Colors.green,
                  ),
                  _MetricTile(
                    title: 'Total Idle',
                    value: _formatDuration(perf.totalIdleDuration),
                    color: scheme.onSurface,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SparklineChart(
                values: cpuValues,
                unit: '%',
                lineColor: Colors.deepOrange,
                emptyLabel: 'CPU sampling unavailable on this platform or collecting…',
                height: 110,
                minFloor: 0,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Compilation + Cache Summary
        _PanelCard(
          scheme: scheme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.timer_outlined, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'Session & Compilation',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _MetricTile(title: 'Open Tabs', value: '${workspace.tabs.length}', color: scheme.onSurface),
                  _MetricTile(title: 'Closed Stack', value: '${workspace.closedTabs.length}', color: scheme.onSurface),
                  _MetricTile(
                    title: 'Build Cache',
                    value: SystemInfoService.formatBytes(widget.buildCacheBytes),
                    color: scheme.onSurface,
                  ),
                  _MetricTile(
                    title: 'Last Engine',
                    value: timings != null ? '${timings.engine.inMilliseconds} ms' : '—',
                    color: Colors.teal,
                  ),
                  _MetricTile(
                    title: 'Last Total',
                    value: timings != null ? '${timings.total.inMilliseconds} ms' : '—',
                    color: Colors.blue,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        PaintingBinding.instance.imageCache
                          ..clear()
                          ..clearLiveImages();
                        widget.onRefreshCache();
                        monitor.sampleNow();
                      },
                      icon: const Icon(Icons.cleaning_services_outlined, size: 15),
                      label: const Text('Clear Image Cache'),
                    ),
                    TextButton(
                      onPressed: monitor.reset,
                      child: const Text('Reset History'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _pressureColor(PressureLevel level) {
    switch (level) {
      case PressureLevel.normal:
        return Colors.green;
      case PressureLevel.elevated:
        return Colors.orange;
      case PressureLevel.critical:
        return Colors.red;
    }
  }

  Color _jitterColor(MemoryJitterStatus status) {
    switch (status) {
      case MemoryJitterStatus.stable:
        return Colors.green;
      case MemoryJitterStatus.jittering:
        return Colors.orange;
      case MemoryJitterStatus.suspectedLeak:
        return Colors.red;
    }
  }

  Color _deltaColor(int delta) {
    if (delta >= PerformanceMonitorController.spikeThresholdBytes) return Colors.red;
    if (delta > 0) return Colors.orange;
    return Colors.green;
  }

  String _formatSignedBytes(int bytes) {
    final sign = bytes > 0 ? '+' : (bytes < 0 ? '-' : '');
    return '$sign${SystemInfoService.formatBytes(bytes.abs())}';
  }

  String _formatDuration(Duration d) {
    if (d.inHours > 0) {
      return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
    }
    if (d.inMinutes > 0) {
      return '${d.inMinutes}m ${d.inSeconds.remainder(60)}s';
    }
    return '${d.inSeconds}s';
  }
}

class _PanelCard extends StatelessWidget {
  final ColorScheme scheme;
  final Widget child;

  const _PanelCard({required this.scheme, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: child,
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatusBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 11.5),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String title;
  final String value;
  final Color color;

  const _MetricTile({
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
        ),
      ],
    );
  }
}

class _SparklineChart extends StatelessWidget {
  final List<double> values;
  final String unit;
  final Color lineColor;
  final String emptyLabel;
  final double height;
  final double? minFloor;

  const _SparklineChart({
    required this.values,
    required this.unit,
    required this.lineColor,
    required this.emptyLabel,
    required this.height,
    this.minFloor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (values.length < 2) {
      return Container(
        height: height,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          emptyLabel,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
      );
    }

    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparklinePainter(
          values: values,
          unit: unit,
          lineColor: lineColor,
          gridColor: scheme.outlineVariant.withValues(alpha: 0.5),
          labelColor: scheme.onSurfaceVariant,
          minFloor: minFloor,
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> values;
  final String unit;
  final Color lineColor;
  final Color gridColor;
  final Color labelColor;
  final double? minFloor;

  _SparklinePainter({
    required this.values,
    required this.unit,
    required this.lineColor,
    required this.gridColor,
    required this.labelColor,
    this.minFloor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 48.0;
    const topPad = 8.0;
    const bottomPad = 8.0;
    final chartW = math.max(10.0, size.width - leftPad - 4);
    final chartH = math.max(10.0, size.height - topPad - bottomPad);

    var minVal = values.reduce(math.min);
    var maxVal = values.reduce(math.max);
    final span = math.max(4.0, (maxVal - minVal) * 0.25);
    minVal = minFloor != null ? math.max(minFloor!, minVal - span) : math.max(0.0, minVal - span);
    maxVal = maxVal + span;
    final range = math.max(1.0, maxVal - minVal);

    // Draw horizontal gridlines + Y labels.
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
    );
    for (var i = 0; i <= 2; i++) {
      final frac = i / 2;
      final y = topPad + chartH * (1 - frac);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);
      final val = minVal + range * frac;
      tp.text = TextSpan(
        text: '${val.toStringAsFixed(0)} $unit',
        style: TextStyle(fontSize: 10, color: labelColor),
      );
      tp.layout(minWidth: leftPad - 6, maxWidth: leftPad - 6);
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    // Build line & area paths.
    final linePath = Path();
    final areaPath = Path();
    for (var i = 0; i < values.length; i++) {
      final x = leftPad + (i / (values.length - 1)) * chartW;
      final norm = ((values[i] - minVal) / range).clamp(0.0, 1.0);
      final y = topPad + chartH * (1 - norm);
      if (i == 0) {
        linePath.moveTo(x, y);
        areaPath.moveTo(x, topPad + chartH);
        areaPath.lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        areaPath.lineTo(x, y);
      }
    }
    areaPath.lineTo(leftPad + chartW, topPad + chartH);
    areaPath.close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.28),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
    canvas.drawPath(areaPath, areaPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.unit != unit;
  }
}
