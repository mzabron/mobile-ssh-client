import 'dart:async';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/widgets.dart';

import 'metrics_collector.dart';
import 'server_metrics.dart';

class MetricsPoller {
  static const visibleInterval = Duration(seconds: 2);
  static const backgroundInterval = Duration(seconds: 30);
  static const processInterval = Duration(seconds: 10);
  static const historyWindow = Duration(minutes: 15);

  final metrics = ValueNotifier<ServerMetrics?>(null);
  final error = ValueNotifier<String?>(null);
  final history = ValueNotifier<List<MetricsPoint>>(const []);

  SSHClient? _client;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _appHidden = false;
  bool _busy = false;
  ServerOs? _os;
  MetricsCollector? _collector;
  int _viewers = 0;
  RawSample? _previous;
  DateTime? _lastProcesses;
  List<ProcessInfo> _processes = const [];

  ServerOs? get os => _os;

  bool get _supported => _os != ServerOs.macos && _os != ServerOs.unknown;

  void start(SSHClient client) {
    _client = client;
    _previous = null;
    _lastProcesses = null;
    _processes = const [];
    history.value = const [];
    _lifecycle = AppLifecycleListener(onStateChange: (state) {
      final hidden = state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused ||
          state == AppLifecycleState.detached;
      if (hidden == _appHidden) return;
      _appHidden = hidden;
      _schedule(_viewers > 0 ? Duration.zero : null);
    });
    _schedule(Duration.zero);
  }

  void stop() {
    _client = null;
    _timer?.cancel();
    _lifecycle?.dispose();
    _lifecycle = null;
    _collector?.close();
    _collector = null;
  }

  void _record(ServerMetrics m) {
    final cutoff = m.updatedAt.subtract(historyWindow);
    history.value = List.unmodifiable([
      for (final p in history.value)
        if (p.time.isAfter(cutoff)) p,
      MetricsPoint.of(m),
    ]);
  }

  void addViewer() {
    _viewers++;
    if (_viewers == 1) _schedule(Duration.zero);
  }

  void removeViewer() {
    if (_viewers > 0) _viewers--;
  }

  void _schedule([Duration? delay]) {
    _timer?.cancel();
    if (_client == null || _appHidden || !_supported) return;
    _timer = Timer(
      delay ?? (_viewers > 0 ? visibleInterval : backgroundInterval),
      _poll,
    );
  }

  Future<void> _poll() async {
    final client = _client;
    if (client == null || _busy) return;
    _busy = true;
    try {
      final os = _os ??= await detectServerOs(client);
      if (!_supported) {
        error.value = os == ServerOs.macos
            ? 'Metrics are not supported on macOS servers yet.'
            : 'Metrics are only supported on Linux and Windows servers.';
        return;
      }
      final collector =
          _collector ??= await MetricsCollector.create(client, os);
      if (_client == null) {
        collector.close();
        return;
      }

      final now = DateTime.now();
      final withProcesses = _viewers > 0 &&
          (_lastProcesses == null ||
              now.difference(_lastProcesses!) >= processInterval);
      final sample = await collector.sample(withProcesses: withProcesses);
      if (sample.processes != null) {
        _processes = sample.processes!;
        _lastProcesses = now;
      }
      final current = ServerMetrics.from(sample, _previous, _processes);
      metrics.value = current;
      _record(current);
      _previous = sample;
      error.value = null;
    } catch (e) {
      _collector?.close();
      _collector = null;
      if (_client != null) error.value = 'Failed to read metrics: $e';
    } finally {
      _busy = false;
      _schedule();
    }
  }
}
