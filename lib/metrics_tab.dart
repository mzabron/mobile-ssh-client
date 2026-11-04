import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'metrics_poller.dart';
import 'server_metrics.dart';
import 'ssh_connection.dart';

class MetricsTab extends StatefulWidget {
  const MetricsTab({super.key, required this.poller, required this.status});

  final MetricsPoller poller;
  final ValueListenable<SshStatus> status;

  @override
  State<MetricsTab> createState() => _MetricsTabState();
}

class _MetricsTabState extends State<MetricsTab> {
  @override
  void initState() {
    super.initState();
    widget.poller.addViewer();
  }

  @override
  void dispose() {
    widget.poller.removeViewer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final poller = widget.poller;
    return ListenableBuilder(
      listenable:
          Listenable.merge([poller.metrics, poller.error, widget.status]),
      builder: (context, _) {
        final m = poller.metrics.value;
        final connected = widget.status.value == SshStatus.connected;
        final error = connected
            ? poller.error.value
            : (m == null
                ? 'Not connected.'
                : 'Not connected — showing the last values.');
        if (m == null) {
          return Center(
            child: error != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(error, textAlign: TextAlign.center),
                  )
                : const CircularProgressIndicator(),
          );
        }
        return _MetricsView(metrics: m, error: error);
      },
    );
  }
}

class _MetricsView extends StatelessWidget {
  const _MetricsView({required this.metrics, required this.error});

  final ServerMetrics metrics;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child:
                Text(error!, style: TextStyle(color: theme.colorScheme.error)),
          ),
        Text('Updated ${_time(m.updatedAt)}', style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        _Section(
          title: 'CPU',
          child: m.cpuPercent == null
              ? const Text('Measuring...')
              : _Bar(
                  fraction: m.cpuPercent! / 100,
                  label: '${m.cpuPercent!.toStringAsFixed(1)}%',
                ),
        ),
        _Section(
          title: 'Memory',
          child: _Bar(
            fraction: m.memFraction,
            label:
                '${_bytes(m.memUsedKb * 1024)} / ${_bytes(m.memTotalKb * 1024)}',
          ),
        ),
        _Section(
          title: 'Disks',
          child: m.disks.isEmpty
              ? const Text('No local disks found')
              : Column(
                  children: [
                    for (final d in m.disks)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: _Bar(
                          title: d.mount,
                          fraction: d.fraction,
                          label:
                              '${_bytes(d.usedKb * 1024)} / ${_bytes(d.totalKb * 1024)}',
                        ),
                      ),
                  ],
                ),
        ),
        _Section(
          title: 'System',
          child: Column(
            children: [
              if (m.load.isNotEmpty)
                _Row('Load average',
                    m.load.map((l) => l.toStringAsFixed(2)).join('  ')),
              _Row('Uptime', _duration(m.uptime)),
              _Row(
                'Network',
                m.rxPerSec == null
                    ? 'Measuring...'
                    : 'â ${_bytes(m.rxPerSec!.round())}/s   â ${_bytes(m.txPerSec!.round())}/s',
              ),
            ],
          ),
        ),
        _Section(
          title: 'Top processes',
          child: m.processes.isEmpty
              ? const Text('Loading...')
              : Table(
                  columnWidths: const {
                    0: FlexColumnWidth(),
                    1: IntrinsicColumnWidth(),
                    2: IntrinsicColumnWidth(),
                  },
                  children: [
                    const TableRow(children: [
                      Text('Name'),
                      Text('  CPU %', textAlign: TextAlign.right),
                      Text('  MEM %', textAlign: TextAlign.right),
                    ]),
                    for (final p in m.processes)
                      TableRow(children: [
                        Text(p.name, overflow: TextOverflow.ellipsis),
                        Text(p.cpu.toStringAsFixed(1),
                            textAlign: TextAlign.right),
                        Text(p.mem.toStringAsFixed(1),
                            textAlign: TextAlign.right),
                      ]),
                  ],
                ),
        ),
      ],
    );
  }

  static String _time(DateTime t) => [t.hour, t.minute, t.second]
      .map((v) => v.toString().padLeft(2, '0'))
      .join(':');

  static String _duration(Duration d) {
    final days = d.inDays;
    final hours = d.inHours % 24;
    final minutes = d.inMinutes % 60;
    return days > 0
        ? '${days}d ${hours}h ${minutes}m'
        : '${hours}h ${minutes}m';
  }

  static String _bytes(int bytes) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({this.title, required this.fraction, required this.label});

  final String? title;
  final double fraction;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (title != null)
              Expanded(child: Text(title!))
            else
              const Spacer(),
            Text(label),
          ],
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: fraction.clamp(0, 1).toDouble(),
          minHeight: 6,
          color: fraction >= 0.9 ? colors.error : colors.primary,
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value),
        ],
      ),
    );
  }
}
