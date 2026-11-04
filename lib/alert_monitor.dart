import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'alerts.dart';
import 'server_metrics.dart';
import 'ssh_connection.dart';

class _Condition {
  DateTime? since;
  bool firing = false;
}

class AlertMonitor {
  AlertMonitor({
    required this.server,
    required this.status,
    required this.metrics,
    required this.metricsError,
    required this.lastError,
    required this.closedByUser,
    required this.settings,
    required this.log,
  }) : _lastStatus = status.value {
    status.addListener(_onStatus);
    metrics.addListener(_onMetrics);
    metricsError.addListener(_onMetricsError);
    settings.addListener(_onSettings);
  }

  factory AlertMonitor.forConnection(SshConnection conn, AlertLog log) =>
      AlertMonitor(
        server: conn.title,
        status: conn.status,
        metrics: conn.metrics.metrics,
        metricsError: conn.metrics.error,
        lastError: () => conn.lastError,
        closedByUser: () => conn.closedByUser,
        settings: conn.alertSettings,
        log: log,
      );

  final String server;
  final ValueListenable<SshStatus> status;
  final ValueListenable<ServerMetrics?> metrics;
  final ValueListenable<String?> metricsError;
  final String? Function() lastError;
  final bool Function() closedByUser;
  final AlertSettings settings;
  final AlertLog log;

  SshStatus _lastStatus;
  bool _metricsDown = false;
  final _conditions = <AlertKind, Map<String, _Condition>>{};

  void dispose() {
    status.removeListener(_onStatus);
    metrics.removeListener(_onMetrics);
    metricsError.removeListener(_onMetricsError);
    settings.removeListener(_onSettings);
  }

  void _emit(
    AlertKind kind,
    AlertSeverity severity,
    String title, [
    String? message,
    DateTime? time,
  ]) {
    if (!settings[kind].enabled) return;
    log.add(AlertEvent(
      time: time ?? DateTime.now(),
      server: server,
      kind: kind,
      severity: severity,
      title: title,
      message: message,
    ));
  }

  void _onStatus() {
    final previous = _lastStatus;
    final current = status.value;
    _lastStatus = current;
    if (current == previous) return;

    switch (current) {
      case SshStatus.connected:
        _emit(AlertKind.connected, AlertSeverity.info, 'Connected to $server');
      case SshStatus.closed:
        if (previous == SshStatus.connected) {
          final byUser = closedByUser();
          _emit(
            AlertKind.disconnected,
            byUser ? AlertSeverity.info : AlertSeverity.warning,
            'Disconnected from $server',
            byUser ? 'Closed by you.' : 'The server closed the session.',
          );
        }
      case SshStatus.error:
        _emit(
          AlertKind.connectionError,
          AlertSeverity.critical,
          previous == SshStatus.connected
              ? 'Connection to $server lost'
              : 'Could not connect to $server',
          lastError(),
        );
      case SshStatus.connecting:
        break;
    }
    if (current != SshStatus.connected) _conditions.clear();
  }

  void _onMetricsError() {
    final error = metricsError.value;
    if (error != null && !_metricsDown) {
      _metricsDown = true;
      _emit(AlertKind.metricsUnavailable, AlertSeverity.warning,
          'Metrics unavailable on $server', error);
    } else if (error == null && _metricsDown) {
      _metricsDown = false;
      _emit(AlertKind.metricsUnavailable, AlertSeverity.info,
          'Metrics available again on $server');
    }
  }

  void _onSettings() {
    _conditions.removeWhere((kind, _) => !settings[kind].enabled);
  }

  void _onMetrics() {
    final m = metrics.value;
    if (m == null) return;
    final t = m.updatedAt;

    if (m.cpuPercent != null) {
      _check(AlertKind.highCpu, 'cpu', 'CPU', m.cpuPercent!, t);
    }
    if (m.memTotalKb > 0) {
      _check(AlertKind.highMemory, 'mem', 'Memory', m.memFraction * 100, t);
    }
    for (final d in m.disks) {
      _check(AlertKind.diskFull, d.mount, d.mount, d.fraction * 100, t);
    }
    if (m.rxPerSec != null && m.txPerSec != null) {
      final mbPerSec = (m.rxPerSec! + m.txPerSec!) / (1024 * 1024);
      _check(AlertKind.highNetwork, 'net', 'Network', mbPerSec, t);
    }
  }

  void _check(
    AlertKind kind,
    String key,
    String subject,
    double value,
    DateTime time,
  ) {
    final config = settings[kind];
    if (!config.enabled) return;
    final spec = metricRuleFor(kind);
    final threshold = config.threshold!;
    final sustain = config.sustain!;
    final c = (_conditions[kind] ??= {}).putIfAbsent(key, _Condition.new);

    if (value >= threshold) {
      c.since ??= time;
      if (!c.firing && time.difference(c.since!) >= sustain) {
        c.firing = true;
        final duration =
            sustain > Duration.zero ? ' for ${formatSustain(sustain)}' : '';
        _emit(
          kind,
          spec.severity,
          '${spec.label} on $server',
          '$subject at ${spec.format(value)}$duration '
              '(threshold ${spec.format(threshold)})',
          time,
        );
      }
    } else if (!c.firing) {
      c.since = null;
    } else if (value < threshold - math.min(spec.hysteresis, threshold / 2)) {
      c
        ..firing = false
        ..since = null;
      _emit(kind, AlertSeverity.info, '${spec.recoveredLabel} on $server',
          '$subject at ${spec.format(value)}', time);
    }
  }
}

String formatSustain(Duration d) {
  if (d == Duration.zero) return 'Immediately';
  if (d.inMinutes == 0) return '${d.inSeconds} s';
  return '${d.inMinutes} min';
}
