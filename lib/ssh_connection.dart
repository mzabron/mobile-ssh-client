import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:xterm/xterm.dart';

import 'alerts.dart';
import 'metrics_poller.dart';

enum SshStatus { connecting, connected, closed, error }

class SshConnection {
  SshConnection({
    required this.host,
    required this.port,
    required this.username,
    this.password,
    this.privateKey,
    this.passphrase,
  });

  final String host;
  final int port;
  final String username;
  final String? password;
  final String? privateKey;
  final String? passphrase;

  final terminal = Terminal(maxLines: 10000);
  final status = ValueNotifier(SshStatus.connecting);
  final metrics = MetricsPoller();
  final alertSettings = AlertSettings();
  String? lastError;
  SSHClient? _client;
  SSHSession? _session;
  int _generation = 0;
  bool _running = false;
  bool closedByUser = false;

  String get title => '$username@$host';

  bool get isActive =>
      status.value == SshStatus.connecting ||
      status.value == SshStatus.connected;

  Future<void> connect() async {
    if (_running) return;
    _running = true;
    final gen = ++_generation;
    bool current() => gen == _generation;
    closedByUser = false;
    lastError = null;
    status.value = SshStatus.connecting;
    terminal.write('Connecting to $host:$port...\r\n');
    SSHClient? client;
    try {
      final identities = privateKey == null
          ? null
          : SSHKeyPair.fromPem(privateKey!, passphrase);

      final socket = await SSHSocket.connect(
        host,
        port,
        timeout: const Duration(seconds: 10),
      );
      if (!current()) {
        socket.destroy();
        return;
      }
      client = SSHClient(
        socket,
        username: username,
        identities: identities,
        onPasswordRequest: password == null ? null : () => password,
      );
      _client = client;

      final session = await client.shell(
        pty: SSHPtyConfig(
          width: terminal.viewWidth,
          height: terminal.viewHeight,
        ),
      );
      if (!current()) {
        session.close();
        return;
      }
      _session = session;
      status.value = SshStatus.connected;
      metrics.start(client);

      session.stdout
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(terminal.write);
      session.stderr
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(terminal.write);

      terminal.onOutput = (data) {
        session.write(Uint8List.fromList(utf8.encode(data)));
      };
      terminal.onResize = (w, h, pw, ph) {
        session.resizeTerminal(w, h, pw, ph);
      };

      await session.done;
      if (current()) {
        terminal.write('\r\n[session closed]\r\n');
        status.value = SshStatus.closed;
      }
    } catch (e) {
      if (current()) {
        lastError = e.toString();
        terminal.write('\r\n[error] $e\r\n');
        status.value = SshStatus.error;
      }
    } finally {
      client?.close();
      if (current()) {
        _running = false;
        _release();
      }
    }
  }

  Future<CommandResult> exec(
    String command, {
    Duration timeout = const Duration(seconds: 20),
    int maxBytes = 16 * 1024,
  }) async {
    final client = _client;
    if (client == null || status.value != SshStatus.connected) {
      throw StateError('Not connected to $title');
    }
    final session = await client.execute(command);
    final stdout = _CappedBuffer(maxBytes);
    final stderr = _CappedBuffer(maxBytes ~/ 4);
    final outDone = session.stdout.listen(stdout.add).asFuture<void>();
    final errDone = session.stderr.listen(stderr.add).asFuture<void>();
    var timedOut = false;
    try {
      await session.done.timeout(timeout);
      await Future.wait([outDone, errDone])
          .timeout(const Duration(seconds: 2), onTimeout: () => const []);
    } on TimeoutException {
      timedOut = true;
      session.close();
    }
    return CommandResult(
      stdout: stdout.text,
      stderr: stderr.text,
      exitCode: session.exitCode,
      timedOut: timedOut,
      truncated: stdout.truncated || stderr.truncated,
    );
  }

  void disconnect() {
    if (!isActive) return;
    _generation++;
    _running = false;
    closedByUser = true;
    _session?.close();
    _client?.close();
    _release();
    terminal.write('\r\n[disconnected]\r\n');
    status.value = SshStatus.closed;
  }

  void _release() {
    metrics.stop();
    _session = null;
    _client = null;
    terminal.onOutput = null;
    terminal.onResize = null;
  }
}

class CommandResult {
  const CommandResult({
    required this.stdout,
    required this.stderr,
    required this.exitCode,
    required this.timedOut,
    required this.truncated,
  });

  final String stdout;
  final String stderr;
  final int? exitCode;
  final bool timedOut;
  final bool truncated;
}

class _CappedBuffer {
  _CappedBuffer(this.limit);

  final int limit;
  final _bytes = BytesBuilder(copy: false);
  bool truncated = false;

  void add(List<int> chunk) {
    final room = limit - _bytes.length;
    if (room <= 0) {
      truncated = true;
      return;
    }
    if (chunk.length > room) {
      _bytes.add(chunk.sublist(0, room));
      truncated = true;
    } else {
      _bytes.add(chunk);
    }
  }

  String get text => utf8.decode(_bytes.toBytes(), allowMalformed: true);
}
