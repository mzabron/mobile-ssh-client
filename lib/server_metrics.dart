const metricsSeparator = '##';

String buildMetricsCommand({required bool withProcesses}) {
  final parts = [
    'head -1 /proc/stat',
    "grep -E '^(MemTotal|MemAvailable):' /proc/meminfo",
    'if command -v timeout >/dev/null; then timeout 5 df -kPl; else df -kPl; fi 2>/dev/null',
    'cat /proc/loadavg /proc/uptime',
    'cat /proc/net/dev',
    if (withProcesses)
      'ps -eo comm,pcpu,pmem --sort=-pcpu 2>/dev/null | head -6',
  ];
  return 'export LC_ALL=C; ${parts.join("; echo '$metricsSeparator'; ")}';
}

class DiskUsage {
  const DiskUsage(this.mount, this.usedKb, this.availableKb);

  final String mount;
  final int usedKb;
  final int availableKb;

  int get totalKb => usedKb + availableKb;
  double get fraction => totalKb == 0 ? 0 : usedKb / totalKb;
}

class ProcessInfo {
  const ProcessInfo(this.name, this.cpu, this.mem);

  final String name;
  final double cpu;
  final double mem;
}

class RawSample {
  RawSample({
    required this.time,
    required this.cpuBusy,
    required this.cpuTotal,
    required this.memTotalKb,
    required this.memAvailableKb,
    required this.disks,
    required this.load,
    required this.uptime,
    required this.netRx,
    required this.netTx,
    required this.processes,
  });

  final DateTime time;
  final int cpuBusy;
  final int cpuTotal;
  final int memTotalKb;
  final int memAvailableKb;
  final List<DiskUsage> disks;
  final List<double> load;
  final Duration uptime;
  final int netRx;
  final int netTx;
  final List<ProcessInfo>? processes;

  static final _ws = RegExp(r'\s+');

  factory RawSample.parse(String output, DateTime time) {
    final sections = output
        .split(RegExp('^$metricsSeparator\$', multiLine: true))
        .map((s) => s.trim())
        .toList();
    if (sections.length < 5) {
      throw FormatException('Unexpected metrics output', output);
    }

    final cpu = sections[0].split(_ws).skip(1).take(8).map(int.parse).toList();
    final cpuTotal = cpu.fold(0, (a, b) => a + b);
    final cpuIdle = cpu[3] + cpu[4];

    int memField(String name) {
      final m =
          RegExp('^$name:\\s+(\\d+)', multiLine: true).firstMatch(sections[1]);
      return m == null ? 0 : int.parse(m.group(1)!);
    }

    final disks = <DiskUsage>[];
    final seen = <String>{};
    for (final line in sections[2].split('\n').skip(1)) {
      final f = line.trim().split(_ws);
      if (f.length < 6) continue;
      final source = f[0];
      if (!source.startsWith('/dev/') || source.startsWith('/dev/loop')) {
        continue;
      }
      if (!seen.add(source)) continue;
      final used = int.tryParse(f[2]);
      final available = int.tryParse(f[3]);
      if (used == null || available == null) continue;
      disks.add(DiskUsage(f.sublist(5).join(' '), used, available));
    }

    final loadLines = sections[3].split('\n');
    final load =
        loadLines[0].trim().split(_ws).take(3).map(double.parse).toList();
    final uptimeSeconds = double.parse(loadLines[1].trim().split(_ws).first);

    var rx = 0, tx = 0;
    for (final line in sections[4].split('\n')) {
      final colon = line.indexOf(':');
      if (colon < 0) continue;
      if (line.substring(0, colon).trim() == 'lo') continue;
      final f = line.substring(colon + 1).trim().split(_ws);
      if (f.length < 9) continue;
      rx += int.tryParse(f[0]) ?? 0;
      tx += int.tryParse(f[8]) ?? 0;
    }

    List<ProcessInfo>? processes;
    if (sections.length > 5) {
      processes = [];
      for (final line in sections[5].split('\n').skip(1)) {
        final f = line.trim().split(_ws);
        if (f.length < 3) continue;
        final cpu = double.tryParse(f[f.length - 2]);
        final mem = double.tryParse(f[f.length - 1]);
        if (cpu == null || mem == null) continue;
        processes
            .add(ProcessInfo(f.sublist(0, f.length - 2).join(' '), cpu, mem));
      }
    }

    return RawSample(
      time: time,
      cpuBusy: cpuTotal - cpuIdle,
      cpuTotal: cpuTotal,
      memTotalKb: memField('MemTotal'),
      memAvailableKb: memField('MemAvailable'),
      disks: disks,
      load: load,
      uptime: Duration(milliseconds: (uptimeSeconds * 1000).round()),
      netRx: rx,
      netTx: tx,
      processes: processes,
    );
  }
}

class ServerMetrics {
  ServerMetrics({
    required this.updatedAt,
    required this.cpuPercent,
    required this.memTotalKb,
    required this.memAvailableKb,
    required this.disks,
    required this.load,
    required this.uptime,
    required this.rxPerSec,
    required this.txPerSec,
    required this.processes,
  });

  final DateTime updatedAt;
  final double? cpuPercent;
  final int memTotalKb;
  final int memAvailableKb;
  final List<DiskUsage> disks;
  final List<double> load;
  final Duration uptime;
  final double? rxPerSec;
  final double? txPerSec;
  final List<ProcessInfo> processes;

  int get memUsedKb => memTotalKb - memAvailableKb;
  double get memFraction => memTotalKb == 0 ? 0 : memUsedKb / memTotalKb;

  factory ServerMetrics.from(
    RawSample current,
    RawSample? previous,
    List<ProcessInfo> processes,
  ) {
    double? cpu, rx, tx;
    if (previous != null) {
      final total = current.cpuTotal - previous.cpuTotal;
      final busy = current.cpuBusy - previous.cpuBusy;
      if (total > 0) cpu = (busy / total * 100).clamp(0, 100).toDouble();

      final seconds =
          current.time.difference(previous.time).inMilliseconds / 1000;
      if (seconds > 0) {
        rx = (current.netRx - previous.netRx) / seconds;
        tx = (current.netTx - previous.netTx) / seconds;
        if (rx < 0 || tx < 0) rx = tx = null;
      }
    }
    return ServerMetrics(
      updatedAt: current.time,
      cpuPercent: cpu,
      memTotalKb: current.memTotalKb,
      memAvailableKb: current.memAvailableKb,
      disks: current.disks,
      load: current.load,
      uptime: current.uptime,
      rxPerSec: rx,
      txPerSec: tx,
      processes: processes,
    );
  }
}

class MetricsPoint {
  const MetricsPoint({
    required this.time,
    required this.cpu,
    required this.mem,
    required this.rx,
    required this.tx,
  });

  factory MetricsPoint.of(ServerMetrics m) => MetricsPoint(
        time: m.updatedAt,
        cpu: m.cpuPercent,
        mem: m.memTotalKb == 0 ? null : m.memFraction * 100,
        rx: m.rxPerSec,
        tx: m.txPerSec,
      );

  final DateTime time;
  final double? cpu;
  final double? mem;
  final double? rx;
  final double? tx;
}
