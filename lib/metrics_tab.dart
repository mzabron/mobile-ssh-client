import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'alerts.dart';
import 'charts.dart';
import 'metrics_collector.dart';
import 'metrics_poller.dart';
import 'server_metrics.dart';
import 'ssh_connection.dart';
import 'theme.dart';
import 'ui.dart';

class MetricsTab extends StatefulWidget {
  const MetricsTab({super.key, required this.connection});

  final SshConnection connection;

  @override
  State<MetricsTab> createState() => _MetricsTabState();
}

class _MetricsTabState extends State<MetricsTab> {
  @override
  void initState() {
    super.initState();
    widget.connection.metrics.addViewer();
  }

  @override
  void dispose() {
    widget.connection.metrics.removeViewer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final conn = widget.connection;
    final poller = conn.metrics;
    return ListenableBuilder(
      listenable: Listenable.merge([
        poller.metrics,
        poller.error,
        poller.history,
        conn.status,
        conn.alertSettings,
      ]),
      builder: (context, _) {
        final m = poller.metrics.value;
        final connected = conn.status.value == SshStatus.connected;
        if (m == null) {
          final message = !connected ? 'Not connected.' : poller.error.value;
          return Center(
            child: message != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(message,
                        style: AppText.meta, textAlign: TextAlign.center),
                  )
                : const CircularProgressIndicator(strokeWidth: 2),
          );
        }
        final (notice, noticeIsProblem) = !connected
            ? ('Not connected — showing the last values.', true)
            : poller.error.value != null
                ? (poller.error.value!, true)
                : (
                    'Synced ${DateTime.now().difference(m.updatedAt).inSeconds} s ago',
                    false
                  );
        return _MetricsView(
          connection: conn,
          metrics: m,
          history: poller.history.value,
          os: poller.os,
          notice: notice,
          noticeIsProblem: noticeIsProblem,
        );
      },
    );
  }
}

class _MetricsView extends StatelessWidget {
  const _MetricsView({
    required this.connection,
    required this.metrics,
    required this.history,
    required this.os,
    required this.notice,
    required this.noticeIsProblem,
  });

  final SshConnection connection;
  final ServerMetrics metrics;
  final List<MetricsPoint> history;
  final ServerOs? os;
  final String notice;
  final bool noticeIsProblem;

  bool _over(AlertKind kind, double value) {
    final rule = connection.alertSettings[kind];
    return rule.enabled && value >= rule.threshold!;
  }

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final conn = connection;
    final osLabel = switch (os) {
      ServerOs.linux => 'Linux',
      ServerOs.windows => 'Windows',
      ServerOs.macos => 'macOS',
      ServerOs.unknown => 'Unknown system',
      null => 'Detecting system…',
    };
    final primaryDisk = m.disks.isEmpty ? null : m.disks.first;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      children: [
        Text(conn.host, style: AppText.heading),
        const SizedBox(height: 4),
        Text(osLabel, style: AppText.meta),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: topBorder,
          child: Column(
            children: [
              DetailRow(
                  'Address', '${conn.username}@${conn.host}:${conn.port}'),
              DetailRow('Uptime', _uptimeLong(m.uptime)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          notice,
          style: AppText.small
              .copyWith(color: noticeIsProblem ? AppColors.warn : null),
        ),
        const SizedBox(height: 32),
        const SectionLabel('Resources'),
        const SizedBox(height: 12),
        _cardRow(
          _cpuCard(m),
          _StatCard(
            label: 'Memory',
            ring: true,
            value: _bytes(m.memUsedKb * 1024),
            detail: 'of ${_bytesText(m.memTotalKb * 1024)}',
            fraction: m.memFraction,
            warn: _over(AlertKind.highMemory, m.memFraction * 100),
          ),
        ),
        if (primaryDisk != null || m.load.isNotEmpty) ...[
          const SizedBox(height: 8),
          _cardRow(
            primaryDisk == null ? null : _diskCard(primaryDisk),
            m.load.isEmpty
                ? null
                : _StatCard(
                    label: 'Load',
                    value: (m.load[0].toStringAsFixed(2), null),
                    detail: '5m ${m.load[1].toStringAsFixed(2)} · '
                        '15m ${m.load[2].toStringAsFixed(2)}',
                  ),
          ),
        ],
        const SizedBox(height: 32),
        _percentHistory('CPU', AlertKind.highCpu, (p) => p.cpu),
        const SizedBox(height: 32),
        _percentHistory('Memory', AlertKind.highMemory, (p) => p.mem),
        if (m.disks.length > 1) ...[
          const SizedBox(height: 32),
          SectionLabel('Disks', trailing: '${m.disks.length} mounted'),
          const SizedBox(height: 8),
          for (final d in m.disks) _diskRow(d),
        ],
        const SizedBox(height: 32),
        const SectionLabel('Network'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _NetCard(label: 'Down', bytesPerSec: m.rxPerSec)),
            const SizedBox(width: 8),
            Expanded(child: _NetCard(label: 'Up', bytesPerSec: m.txPerSec)),
          ],
        ),
        const SizedBox(height: 20),
        _networkHistory(m),
        const SizedBox(height: 32),
        SectionLabel('Processes · by CPU',
            trailing: m.processes.isEmpty ? null : 'top ${m.processes.length}'),
        const SizedBox(height: 8),
        if (m.processes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 11),
            child: Text('Loading…', style: AppText.caption),
          )
        else
          RankedBars(
            valueHeader: 'CPU',
            trailingHeader: 'Mem',
            max: math.max(100, m.processes.map((p) => p.cpu).reduce(math.max)),
            items: [
              for (final p in m.processes)
                RankedBarItem(p.name, p.cpu, '${p.cpu.toStringAsFixed(1)}%',
                    '${p.mem.toStringAsFixed(1)}%'),
            ],
          ),
      ],
    );
  }

  double? _threshold(AlertKind kind) {
    final rule = connection.alertSettings[kind];
    return rule.enabled ? rule.threshold : null;
  }

  static String _percent(double v) => '${v.toStringAsFixed(0)}%';

  Widget _percentHistory(
    String label,
    AlertKind kind,
    double? Function(MetricsPoint) value,
  ) {
    final values = [for (final p in history) value(p)];
    final present = values.whereType<double>();
    final peak = present.isEmpty ? null : present.reduce(math.max);
    final limit = _threshold(kind);
    final summary = [
      if (peak != null) 'peak ${_percent(peak)}',
      if (limit != null) 'limit ${_percent(limit)}',
    ].join(' · ');
    return Column(
      children: [
        SectionLabel('$label · last 15 min',
            trailing: summary.isEmpty ? null : summary),
        const SizedBox(height: 12),
        TimeSeriesChart(
          times: [for (final p in history) p.time],
          series: [ChartSeries(label, AppColors.textPrimary, values)],
          window: MetricsPoller.historyWindow,
          maxY: 100,
          threshold: limit,
          format: _percent,
          semanticLabel: '$label usage over the last 15 minutes'
              '${peak == null ? '' : ', peak ${_percent(peak)}'}',
        ),
      ],
    );
  }

  Widget _networkHistory(ServerMetrics m) {
    String rate(double v) => '${_bytesText(v.round())}/s';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Network · last 15 min'),
        const SizedBox(height: 8),
        ChartLegend(entries: [
          (
            AppColors.series1,
            'Down',
            m.rxPerSec == null ? '–' : rate(m.rxPerSec!)
          ),
          (
            AppColors.series2,
            'Up',
            m.txPerSec == null ? '–' : rate(m.txPerSec!)
          ),
        ]),
        const SizedBox(height: 12),
        TimeSeriesChart(
          times: [for (final p in history) p.time],
          series: [
            ChartSeries(
                'Down', AppColors.series1, [for (final p in history) p.rx]),
            ChartSeries(
                'Up', AppColors.series2, [for (final p in history) p.tx]),
          ],
          window: MetricsPoller.historyWindow,
          format: rate,
          binaryUnits: true,
          semanticLabel: 'Network download and upload over the last 15 minutes',
        ),
      ],
    );
  }

  Widget _cardRow(Widget? left, Widget? right) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (left != null) Expanded(child: left),
            if (left != null && right != null) const SizedBox(width: 8),
            if (right != null) Expanded(child: right),
          ],
        ),
      );

  Widget _cpuCard(ServerMetrics m) {
    final cpu = m.cpuPercent;
    return _StatCard(
      label: 'CPU',
      ring: true,
      value: cpu == null ? ('–', null) : (cpu.toStringAsFixed(0), '%'),
      detail: cpu == null ? 'measuring…' : 'all cores',
      fraction: cpu == null ? 0 : cpu / 100,
      warn: cpu != null && _over(AlertKind.highCpu, cpu),
    );
  }

  Widget _diskCard(DiskUsage d) => _StatCard(
        label: 'Disk',
        value: _bytes(d.usedKb * 1024),
        detail: 'of ${_bytesText(d.totalKb * 1024)} · ${d.mount}',
        fraction: d.fraction,
        warn: _over(AlertKind.diskFull, d.fraction * 100),
      );

  Widget _diskRow(DiskUsage d) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(d.mount,
                      style:
                          AppText.mono12.copyWith(color: AppColors.textPrimary),
                      overflow: TextOverflow.ellipsis),
                ),
                Text(
                  '${_bytesText(d.usedKb * 1024)} / ${_bytesText(d.totalKb * 1024)}',
                  style: AppText.mono12,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ThinBar(
              fraction: d.fraction,
              warn: _over(AlertKind.diskFull, d.fraction * 100),
            ),
          ],
        ),
      );

  static String _uptimeLong(Duration d) {
    final days = d.inDays;
    final hours = d.inHours % 24;
    final minutes = d.inMinutes % 60;
    return days > 0
        ? '${days}d ${hours}h ${minutes}m'
        : '${hours}h ${minutes}m';
  }
}

(String, String?) _bytes(num bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  var text = value.toStringAsFixed(unit == 0 || value >= 100 ? 0 : 1);
  if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  return (text, units[unit]);
}

String _bytesText(num bytes) {
  final (value, unit) = _bytes(bytes);
  return '$value $unit';
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    this.detail,
    this.fraction,
    this.warn = false,
    this.ring = false,
  });

  final String label;
  final (String, String?) value;
  final String? detail;
  final double? fraction;
  final bool warn;
  final bool ring;

  static const _ringSize = 92.0;

  static final _decoration = BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(12),
  );

  @override
  Widget build(BuildContext context) => ring ? _ringCard() : _barCard();

  Widget _barCard() {
    final (number, unit) = value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.section),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(number,
                  style: AppText.statValue
                      .copyWith(color: warn ? AppColors.warn : null)),
              if (unit != null) ...[
                const SizedBox(width: 3),
                Text(unit, style: AppText.statUnit),
              ],
            ],
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(detail!,
                style: AppText.mono11, overflow: TextOverflow.ellipsis),
          ],
          if (fraction != null) ...[
            const SizedBox(height: 8),
            ThinBar(fraction: fraction!, warn: warn),
          ],
        ],
      ),
    );
  }

  Widget _ringCard() {
    final (number, unit) = value;
    final reading = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          number,
          style: AppText.netValue.copyWith(color: warn ? AppColors.warn : null),
        ),
        if (unit != null) ...[
          const SizedBox(width: 2),
          Text(unit, style: AppText.netUnit),
        ],
      ],
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.section),
          const SizedBox(height: 12),
          Center(
            child: SizedBox.square(
              dimension: _ringSize,
              child: CustomPaint(
                painter: _RingPainter(
                  fraction: fraction ?? 0,
                  color: warn ? AppColors.warn : AppColors.textPrimary,
                ),
                child: Center(child: reading),
              ),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 12),
            Center(
              child: Text(detail!,
                  style: AppText.mono11, overflow: TextOverflow.ellipsis),
            ),
          ],
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  static const _stroke = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(_stroke / 2);
    canvas.drawArc(
      arcRect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = AppColors.surfaceRaised
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke,
    );
    final f = fraction.clamp(0.0, 1.0);
    if (f <= 0) return;
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      2 * math.pi * f,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.color != color;
}

class _NetCard extends StatelessWidget {
  const _NetCard({required this.label, required this.bytesPerSec});

  final String label;
  final double? bytesPerSec;

  @override
  Widget build(BuildContext context) {
    final rate = bytesPerSec;
    final (number, unit) = rate == null ? ('–', null) : _bytes(rate.round());
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.section),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(number, style: AppText.netValue),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text('$unit/s', style: AppText.netUnit),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
