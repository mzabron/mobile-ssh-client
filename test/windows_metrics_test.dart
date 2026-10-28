import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/server_metrics.dart';
import 'package:mobile_ssh_client/windows_metrics.dart';

String line({
  required int idle,
  required int time,
  required int rx,
  bool withProcesses = true,
}) =>
    jsonEncode({
      'cpuIdle': idle,
      'cpuTime': time,
      'memTotal': 33402940,
      'memFree': 13360000,
      'uptime': 17017.36,
      'rx': rx,
      'tx': 1000,
      'disks': [
        {'free': 106704683008, 'id': 'C:', 'size': 1022870155264},
        {'free': 464455991296, 'id': 'D:', 'size': 512090963968},
      ],
      if (withProcesses)
        'processes': [
          {'name': 'powershell', 'cpu': 6.2, 'mem': 0.2},
          {'name': 'ms-teams', 'cpu': 4.2, 'mem': 1.5},
        ],
    });

void main() {
  test('parses a Windows sample', () {
    final s = parseWindowsSample(
      line(idle: 157708183593, time: 134376660680245106, rx: 3441616741),
      DateTime(2026),
    );
    expect(s.memTotalKb, 33402940);
    expect(s.memAvailableKb, 13360000);
    expect(s.disks.map((d) => d.mount), ['C:', 'D:']);
    expect(s.disks.first.availableKb, 106704683008 ~/ 1024);
    expect(s.load, isEmpty);
    expect(s.uptime.inHours, 4);
    expect(s.processes!.first.name, 'powershell');
    expect(s.processes!.first.cpu, 6.2);
  });

  test('processes are optional', () {
    final s = parseWindowsSample(
      line(idle: 0, time: 1, rx: 0, withProcesses: false),
      DateTime(2026),
    );
    expect(s.processes, isNull);
  });

  test('cpu comes from idle time versus elapsed time', () {
    final t0 = DateTime(2026);
    final a =
        parseWindowsSample(line(idle: 1000000, time: 50000000, rx: 0), t0);
    final b = parseWindowsSample(
      line(idle: 1000000 + 15000000, time: 50000000 + 20000000, rx: 4000),
      t0.add(const Duration(seconds: 2)),
    );
    final m = ServerMetrics.from(b, a, const []);
    expect(m.cpuPercent, closeTo(25, 1e-9));
    expect(m.rxPerSec, 2000);
  });

  test('command fits the cmd.exe length limit and decodes to the script', () {
    final cmd = buildWindowsMetricsCommand();
    expect(cmd.length, lessThan(8191));
    final bytes = base64.decode(cmd.split(' ').last);
    final script = String.fromCharCodes([
      for (var i = 0; i < bytes.length; i += 2) bytes[i] | (bytes[i + 1] << 8),
    ]);
    expect(script, contains(r'foreach ($req in $input)'));
  });
}
