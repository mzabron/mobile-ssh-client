import 'dart:convert';

import 'server_metrics.dart';

const _script = r'''
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'SilentlyContinue'
$cores = [Environment]::ProcessorCount
$prev = @{}
$prevTime = $null
foreach ($req in $input) {
  $os = Get-CimInstance Win32_OperatingSystem
  $cpu = Get-CimInstance Win32_PerfRawData_PerfOS_Processor -Filter "Name='_Total'"
  $net = Get-CimInstance Win32_PerfRawData_Tcpip_NetworkInterface
  $r = [ordered]@{
    cpuIdle = [uint64]$cpu.PercentProcessorTime
    cpuTime = [uint64]$cpu.Timestamp_Sys100NS
    memTotal = [uint64]$os.TotalVisibleMemorySize
    memFree = [uint64]$os.FreePhysicalMemory
    uptime = ((Get-Date) - $os.LastBootUpTime).TotalSeconds
    rx = [uint64]($net | Measure-Object BytesReceivedPersec -Sum).Sum
    tx = [uint64]($net | Measure-Object BytesSentPersec -Sum).Sum
    disks = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
      @{ id = $_.DeviceID; size = [uint64]$_.Size; free = [uint64]$_.FreeSpace }
    })
  }
  if ($req -eq 'p') {
    $now = Get-Date
    $cur = @{}
    $list = foreach ($p in Get-Process) {
      if ($p.CPU -eq $null) { continue }
      $cur[$p.Id] = $p.CPU
      if ($prevTime -and $prev.ContainsKey($p.Id)) {
        $pct = ($p.CPU - $prev[$p.Id]) / (($now - $prevTime).TotalSeconds * $cores) * 100
      } elseif ($p.StartTime) {
        $pct = $p.CPU / (($now - $p.StartTime).TotalSeconds * $cores) * 100
      } else {
        $pct = 0
      }
      @{
        name = $p.ProcessName
        cpu = [math]::Round([math]::Max($pct, 0), 1)
        mem = [math]::Round($p.WorkingSet64 / 1024 / $r.memTotal * 100, 1)
      }
    }
    $prev = $cur
    $prevTime = $now
    $r.processes = @($list | Sort-Object { $_.cpu } -Descending | Select-Object -First 5)
  }
  [Console]::Out.WriteLine(($r | ConvertTo-Json -Compress -Depth 4))
  [Console]::Out.Flush()
}
''';

String buildWindowsMetricsCommand() {
  final bytes = <int>[];
  for (final unit in _script.codeUnits) {
    bytes
      ..add(unit & 0xff)
      ..add(unit >> 8);
  }
  return 'powershell -NoProfile -NonInteractive -EncodedCommand '
      '${base64.encode(bytes)}';
}

RawSample parseWindowsSample(String line, DateTime time) {
  final json = jsonDecode(line) as Map<String, dynamic>;
  int i(Object? v) => (v as num?)?.toInt() ?? 0;

  final cpuTime = i(json['cpuTime']);
  final cpuIdle = i(json['cpuIdle']);

  final disks = [
    for (final d in (json['disks'] as List? ?? const []))
      DiskUsage(
        d['id'] as String,
        (i(d['size']) - i(d['free'])) ~/ 1024,
        i(d['free']) ~/ 1024,
      ),
  ];

  final rawProcesses = json['processes'] as List?;
  final processes = rawProcesses == null
      ? null
      : [
          for (final p in rawProcesses)
            ProcessInfo(
              p['name'] as String,
              (p['cpu'] as num).toDouble(),
              (p['mem'] as num).toDouble(),
            ),
        ];

  return RawSample(
    time: time,
    cpuBusy: cpuTime - cpuIdle,
    cpuTotal: cpuTime,
    memTotalKb: i(json['memTotal']),
    memAvailableKb: i(json['memFree']),
    disks: disks,
    load: const [],
    uptime: Duration(milliseconds: ((json['uptime'] as num) * 1000).round()),
    netRx: i(json['rx']),
    netTx: i(json['tx']),
    processes: processes,
  );
}
