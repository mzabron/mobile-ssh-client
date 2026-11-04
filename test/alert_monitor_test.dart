import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/alert_monitor.dart';
import 'package:mobile_ssh_client/alerts.dart';
import 'package:mobile_ssh_client/server_metrics.dart';
import 'package:mobile_ssh_client/ssh_connection.dart';

final t0 = DateTime(2026, 1, 1, 12);

ServerMetrics sample(
  int seconds, {
  double cpu = 10,
  double memUsed = 0.2,
  List<DiskUsage> disks = const [],
  double netMbPerSec = 0,
}) =>
    ServerMetrics(
      updatedAt: t0.add(Duration(seconds: seconds)),
      cpuPercent: cpu,
      memTotalKb: 1000,
      memAvailableKb: (1000 * (1 - memUsed)).round(),
      disks: disks,
      load: const [],
      uptime: const Duration(hours: 1),
      rxPerSec: netMbPerSec * 1024 * 1024,
      txPerSec: 0,
      processes: const [],
    );

DiskUsage disk(String mount, double fraction) => DiskUsage(
    mount, (fraction * 1000).round(), ((1 - fraction) * 1000).round());

void main() {
  late ValueNotifier<SshStatus> status;
  late ValueNotifier<ServerMetrics?> metrics;
  late ValueNotifier<String?> metricsError;
  late AlertSettings settings;
  late AlertLog log;
  late AlertMonitor monitor;
  String? lastError;
  var byUser = false;

  List<String> titles() => log.events.reversed.map((e) => e.title).toList();

  setUp(() {
    status = ValueNotifier(SshStatus.connecting);
    metrics = ValueNotifier(null);
    metricsError = ValueNotifier(null);
    settings = AlertSettings();
    log = AlertLog();
    lastError = null;
    byUser = false;
    monitor = AlertMonitor(
      server: 'root@prod',
      status: status,
      metrics: metrics,
      metricsError: metricsError,
      lastError: () => lastError,
      closedByUser: () => byUser,
      settings: settings,
      log: log,
    );
  });

  tearDown(() => monitor.dispose());

  test('connection lifecycle events', () {
    status.value = SshStatus.connected;
    status.value = SshStatus.closed;
    expect(titles(), ['Connected to root@prod', 'Disconnected from root@prod']);
    expect(log.events.first.severity, AlertSeverity.warning);
  });

  test('connect failure vs lost connection', () {
    lastError = 'Connection refused';
    status.value = SshStatus.error;
    expect(log.events.single.title, 'Could not connect to root@prod');
    expect(log.events.single.message, 'Connection refused');
    expect(log.events.single.severity, AlertSeverity.critical);

    status.value = SshStatus.connected;
    status.value = SshStatus.error;
    expect(log.events.first.title, 'Connection to root@prod lost');
  });

  test('user disconnect is logged as info', () {
    status.value = SshStatus.connected;
    byUser = true;
    status.value = SshStatus.closed;
    expect(log.events.first.title, 'Disconnected from root@prod');
    expect(log.events.first.message, 'Closed by you.');
    expect(log.events.first.severity, AlertSeverity.info);
    expect(log.unread, 0);
  });

  test('high cpu fires only after it is sustained, once', () {
    status.value = SshStatus.connected;
    metrics.value = sample(0, cpu: 95);
    metrics.value = sample(30, cpu: 97);
    expect(titles(), isNot(contains('High CPU usage on root@prod')));

    metrics.value = sample(60, cpu: 96);
    metrics.value = sample(90, cpu: 99);
    final cpuAlerts =
        log.events.where((e) => e.kind == AlertKind.highCpu).toList();
    expect(cpuAlerts, hasLength(1));
    expect(cpuAlerts.single.message, 'CPU at 96% for 1 min (threshold 90%)');
  });

  test('a dip below the threshold restarts the sustain timer', () {
    status.value = SshStatus.connected;
    metrics.value = sample(0, cpu: 95);
    metrics.value = sample(30, cpu: 80);
    metrics.value = sample(60, cpu: 95);
    expect(log.events.where((e) => e.kind == AlertKind.highCpu), isEmpty);
  });

  test('recovery needs to drop below threshold minus hysteresis', () {
    settings.update(AlertKind.highCpu, sustain: Duration.zero);
    status.value = SshStatus.connected;
    metrics.value = sample(0, cpu: 95);
    metrics.value = sample(2, cpu: 88);
    expect(titles().last, 'High CPU usage on root@prod');

    metrics.value = sample(4, cpu: 80);
    expect(titles().last, 'CPU usage back to normal on root@prod');
    expect(log.events.first.severity, AlertSeverity.info);
  });

  test('low thresholds can still recover', () {
    settings.update(AlertKind.highCpu, threshold: 4, sustain: Duration.zero);
    status.value = SshStatus.connected;
    metrics.value = sample(0, cpu: 10);
    metrics.value = sample(2, cpu: 1);
    expect(titles().last, 'CPU usage back to normal on root@prod');
  });

  test('disks are tracked separately and fire immediately by default', () {
    status.value = SshStatus.connected;
    metrics.value = sample(0, disks: [disk('/', 0.5), disk('/data', 0.93)]);
    final diskAlerts =
        log.events.where((e) => e.kind == AlertKind.diskFull).toList();
    expect(diskAlerts, hasLength(1));
    expect(diskAlerts.single.message, '/data at 93% (threshold 90%)');
  });

  test('disabled rules stay silent, custom thresholds apply', () {
    settings.update(AlertKind.highMemory, enabled: false);
    settings.update(AlertKind.highCpu, threshold: 50, sustain: Duration.zero);
    status.value = SshStatus.connected;
    metrics.value = sample(0, cpu: 60, memUsed: 0.99);
    expect(log.events.where((e) => e.kind == AlertKind.highMemory), isEmpty);
    expect(log.events.first.title, 'High CPU usage on root@prod');
  });

  test('network rule is off by default', () {
    status.value = SshStatus.connected;
    for (var s = 0; s <= 120; s += 30) {
      metrics.value = sample(s, netMbPerSec: 500);
    }
    expect(log.events.where((e) => e.kind == AlertKind.highNetwork), isEmpty);

    settings.update(AlertKind.highNetwork, enabled: true);
    for (var s = 150; s <= 240; s += 30) {
      metrics.value = sample(s, netMbPerSec: 500);
    }
    expect(
        log.events.where((e) => e.kind == AlertKind.highNetwork), hasLength(1));
  });

  test('metrics unavailable is reported once and recovery once', () {
    metricsError.value = 'Failed to read metrics: timeout';
    metricsError.value = 'Failed to read metrics: other';
    metricsError.value = null;
    expect(titles(), [
      'Metrics unavailable on root@prod',
      'Metrics available again on root@prod',
    ]);
  });

  test('unread counts warnings and critical only', () {
    status.value = SshStatus.connected;
    expect(log.unread, 0);
    status.value = SshStatus.closed;
    expect(log.unread, 1);
    log.markAllRead();
    expect(log.unread, 0);
  });
}
