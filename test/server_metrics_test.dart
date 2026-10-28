import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/server_metrics.dart';

String output({
  required String cpu,
  required int rx,
  required int tx,
  bool withProcesses = true,
}) =>
    '''
cpu  $cpu
##
MemTotal:        8000000 kB
MemAvailable:    2000000 kB
##
Filesystem     1024-blocks      Used Available Capacity Mounted on
udev               4000000         0   4000000       0% /dev
/dev/sda1        100000000  41000000  59000000      41% /
/dev/loop0           60000     60000         0     100% /snap/core/1
/dev/sdb1         20000000  19000000   1000000      95% /mnt/my data
##
0.82 1.10 1.25 2/345 6789
1054800.50 4000000.00
##
Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
    lo: 999999 10 0 0 0 0 0 0 999999 10 0 0 0 0 0 0
  eth0: $rx 100 0 0 0 0 0 0 $tx 50 0 0 0 0 0 0
${withProcesses ? '''##
COMMAND         %CPU %MEM
java            85.3 30.1
Web Content      4.0  2.5
sshd             0.1  0.1
''' : ''}''';

void main() {
  test('parses a single sample', () {
    final s = RawSample.parse(
      output(cpu: '100 0 50 800 50 0 0 0 0 0', rx: 1000, tx: 500),
      DateTime(2026),
    );
    expect(s.cpuTotal, 1000);
    expect(s.cpuBusy, 150);
    expect(s.memTotalKb, 8000000);
    expect(s.memAvailableKb, 2000000);
    expect(s.disks.map((d) => d.mount), ['/', '/mnt/my data']);
    expect(s.disks.first.fraction, closeTo(0.41, 1e-9));
    expect(s.load, [0.82, 1.10, 1.25]);
    expect(s.uptime.inDays, 12);
    expect(s.netRx, 1000);
    expect(s.netTx, 500);
    expect(s.processes!.map((p) => p.name), ['java', 'Web Content', 'sshd']);
    expect(s.processes!.first.cpu, 85.3);
  });

  test('processes section is optional', () {
    final s = RawSample.parse(
      output(cpu: '1 0 0 1 0 0 0 0', rx: 0, tx: 0, withProcesses: false),
      DateTime(2026),
    );
    expect(s.processes, isNull);
  });

  test('cpu and network rates come from the difference of two samples', () {
    final t0 = DateTime(2026);
    final first = RawSample.parse(
      output(cpu: '100 0 50 800 50 0 0 0', rx: 1000, tx: 500),
      t0,
    );
    final second = RawSample.parse(
      output(cpu: '160 0 70 820 50 0 0 0', rx: 5000, tx: 2500),
      t0.add(const Duration(seconds: 2)),
    );

    expect(ServerMetrics.from(first, null, const []).cpuPercent, isNull);

    final m = ServerMetrics.from(second, first, const []);
    expect(m.cpuPercent, closeTo(80, 1e-9));
    expect(m.rxPerSec, 2000);
    expect(m.txPerSec, 1000);
    expect(m.memFraction, 0.75);
  });

  test('command includes ps only when requested', () {
    expect(
        buildMetricsCommand(withProcesses: false), isNot(contains('ps -eo')));
    expect(buildMetricsCommand(withProcesses: true), contains('ps -eo'));
  });
}
