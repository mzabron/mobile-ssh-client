import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import 'server_metrics.dart';
import 'windows_metrics.dart';

enum ServerOs { linux, windows, macos, unknown }

const _timeout = Duration(seconds: 10);

Future<String> _run(SSHClient client, String command) async {
  final out = await client.run(command, stderr: false).timeout(_timeout);
  return utf8.decode(out, allowMalformed: true).trim();
}

Future<ServerOs> detectServerOs(SSHClient client) async {
  final uname = await _run(client, 'uname -s');
  if (uname == 'Linux') return ServerOs.linux;
  if (uname == 'Darwin') return ServerOs.macos;
  if (RegExp('^(MINGW|MSYS|CYGWIN)').hasMatch(uname)) return ServerOs.windows;

  final platform = await _run(
    client,
    'powershell -NoProfile -NonInteractive -Command "[Environment]::OSVersion.Platform"',
  );
  if (platform == 'Win32NT') return ServerOs.windows;
  return ServerOs.unknown;
}

abstract class MetricsCollector {
  static Future<MetricsCollector> create(SSHClient client, ServerOs os) async {
    switch (os) {
      case ServerOs.linux:
        return LinuxCollector(client);
      case ServerOs.windows:
        return WindowsCollector.start(client);
      case ServerOs.macos:
      case ServerOs.unknown:
        throw UnsupportedError('No metrics collector for $os');
    }
  }

  Future<RawSample> sample({required bool withProcesses});

  void close();
}

class LinuxCollector implements MetricsCollector {
  LinuxCollector(this._client);

  final SSHClient _client;

  @override
  Future<RawSample> sample({required bool withProcesses}) async {
    final now = DateTime.now();
    final out =
        await _run(_client, buildMetricsCommand(withProcesses: withProcesses));
    return RawSample.parse(out, now);
  }

  @override
  void close() {}
}

class WindowsCollector implements MetricsCollector {
  WindowsCollector._(this._session, this._lines);

  final SSHSession _session;
  final StreamIterator<String> _lines;

  static Future<WindowsCollector> start(SSHClient client) async {
    final session = await client.execute(buildWindowsMetricsCommand());
    final lines = StreamIterator(session.stdout
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter()));
    return WindowsCollector._(session, lines);
  }

  @override
  Future<RawSample> sample({required bool withProcesses}) async {
    final now = DateTime.now();
    _session.write(utf8.encode(withProcesses ? 'p\n' : 's\n'));
    while (true) {
      if (!await _lines.moveNext().timeout(_timeout)) {
        throw StateError('Metrics process on the server exited');
      }
      final line = _lines.current.trim();
      if (line.startsWith('{')) return parseWindowsSample(line, now);
    }
  }

  @override
  void close() {
    _session.close();
  }
}
