import 'package:flutter/foundation.dart';

enum AlertSeverity { info, warning, critical }

enum AlertKind {
  connected,
  disconnected,
  connectionError,
  metricsUnavailable,
  highCpu,
  highMemory,
  diskFull,
  highNetwork,
}

class AlertEvent {
  const AlertEvent({
    required this.time,
    required this.server,
    required this.kind,
    required this.severity,
    required this.title,
    this.message,
  });

  final DateTime time;
  final String server;
  final AlertKind kind;
  final AlertSeverity severity;
  final String title;
  final String? message;
}

class AlertLog extends ChangeNotifier {
  static const maxEvents = 500;

  final _events = <AlertEvent>[];
  int _unread = 0;

  List<AlertEvent> get events => _events.reversed.toList(growable: false);

  int get unread => _unread;

  void add(AlertEvent event) {
    _events.add(event);
    if (_events.length > maxEvents) _events.removeAt(0);
    if (event.severity != AlertSeverity.info) _unread++;
    notifyListeners();
  }

  void markAllRead() {
    if (_unread == 0) return;
    _unread = 0;
    notifyListeners();
  }

  void clear() {
    _events.clear();
    _unread = 0;
    notifyListeners();
  }
}

class EventRuleSpec {
  const EventRuleSpec(this.kind, this.label, this.description);

  final AlertKind kind;
  final String label;
  final String description;
}

const eventRules = [
  EventRuleSpec(AlertKind.connected, 'Connected', 'A session was established'),
  EventRuleSpec(AlertKind.disconnected, 'Disconnected', 'A session was closed'),
  EventRuleSpec(AlertKind.connectionError, 'Connection errors',
      'Could not connect, or the connection was lost'),
  EventRuleSpec(AlertKind.metricsUnavailable, 'Metrics unavailable',
      'Server metrics could not be read'),
];

class MetricRuleSpec {
  const MetricRuleSpec({
    required this.kind,
    required this.label,
    required this.recoveredLabel,
    required this.description,
    required this.unit,
    required this.min,
    required this.max,
    required this.step,
    required this.hysteresis,
    required this.severity,
    required this.defaultThreshold,
    required this.defaultSustain,
    this.defaultEnabled = true,
  });

  final AlertKind kind;
  final String label;
  final String recoveredLabel;
  final String description;
  final String unit;
  final double min;
  final double max;
  final double step;
  final double hysteresis;
  final AlertSeverity severity;
  final double defaultThreshold;
  final Duration defaultSustain;
  final bool defaultEnabled;

  String format(double value) {
    final rounded = value.roundToDouble();
    if (unit != '%') return '${value.toStringAsFixed(1)} $unit';
    final whole = (value - rounded).abs() < 0.05;
    return '${value.toStringAsFixed(whole ? 0 : 1)}%';
  }
}

const metricRules = [
  MetricRuleSpec(
    kind: AlertKind.highCpu,
    label: 'High CPU usage',
    recoveredLabel: 'CPU usage back to normal',
    description: 'CPU usage stays above the threshold',
    unit: '%',
    min: 0,
    max: 100,
    step: 5,
    hysteresis: 5,
    severity: AlertSeverity.warning,
    defaultThreshold: 90,
    defaultSustain: Duration(minutes: 1),
  ),
  MetricRuleSpec(
    kind: AlertKind.highMemory,
    label: 'High memory usage',
    recoveredLabel: 'Memory usage back to normal',
    description: 'Memory usage stays above the threshold',
    unit: '%',
    min: 0,
    max: 100,
    step: 5,
    hysteresis: 5,
    severity: AlertSeverity.warning,
    defaultThreshold: 90,
    defaultSustain: Duration(minutes: 1),
  ),
  MetricRuleSpec(
    kind: AlertKind.diskFull,
    label: 'Disk almost full',
    recoveredLabel: 'Disk usage back to normal',
    description: 'Any disk is fuller than the threshold',
    unit: '%',
    min: 0,
    max: 100,
    step: 1,
    hysteresis: 2,
    severity: AlertSeverity.warning,
    defaultThreshold: 90,
    defaultSustain: Duration.zero,
  ),
  MetricRuleSpec(
    kind: AlertKind.highNetwork,
    label: 'High network traffic',
    recoveredLabel: 'Network traffic back to normal',
    description: 'Download + upload stays above the threshold',
    unit: 'MB/s',
    min: 1,
    max: 200,
    step: 1,
    hysteresis: 1,
    severity: AlertSeverity.info,
    defaultThreshold: 50,
    defaultSustain: Duration(minutes: 1),
    defaultEnabled: false,
  ),
];

MetricRuleSpec metricRuleFor(AlertKind kind) =>
    metricRules.firstWhere((r) => r.kind == kind);

class RuleConfig {
  RuleConfig({required this.enabled, this.threshold, this.sustain});

  bool enabled;
  double? threshold;
  Duration? sustain;

  RuleConfig copy() =>
      RuleConfig(enabled: enabled, threshold: threshold, sustain: sustain);

  bool sameAs(RuleConfig other) =>
      enabled == other.enabled &&
      threshold == other.threshold &&
      sustain == other.sustain;
}

class AlertSettings extends ChangeNotifier {
  AlertSettings() {
    _setDefaults();
  }

  final _rules = <AlertKind, RuleConfig>{};

  RuleConfig operator [](AlertKind kind) => _rules[kind]!;

  AlertSettings copy() => AlertSettings()..applyFrom(this);

  bool sameAs(AlertSettings other) =>
      _rules.keys.every((k) => _rules[k]!.sameAs(other[k]));

  void applyFrom(AlertSettings other) {
    for (final kind in _rules.keys) {
      _rules[kind] = other[kind].copy();
    }
    notifyListeners();
  }

  void update(
    AlertKind kind, {
    bool? enabled,
    double? threshold,
    Duration? sustain,
  }) {
    final rule = _rules[kind]!;
    if (enabled != null) rule.enabled = enabled;
    if (threshold != null) rule.threshold = threshold;
    if (sustain != null) rule.sustain = sustain;
    notifyListeners();
  }

  void reset() {
    _setDefaults();
    notifyListeners();
  }

  void _setDefaults() {
    for (final r in eventRules) {
      _rules[r.kind] = RuleConfig(enabled: true);
    }
    for (final r in metricRules) {
      _rules[r.kind] = RuleConfig(
        enabled: r.defaultEnabled,
        threshold: r.defaultThreshold,
        sustain: r.defaultSustain,
      );
    }
  }
}
