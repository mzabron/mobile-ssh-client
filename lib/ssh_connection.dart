import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:xterm/xterm.dart';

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
  SSHClient? _client;
  SSHSession? _session;
  bool _closed = false;

  String get title => '$username@$host';

  Future<void> connect() async {
    terminal.write('Connecting to $host:$port...\r\n');
    try {
      final identities = privateKey == null
          ? null
          : SSHKeyPair.fromPem(privateKey!, passphrase);

      final socket = await SSHSocket.connect(
        host,
        port,
        timeout: const Duration(seconds: 10),
      );
      if (_closed) {
        socket.destroy();
        return;
      }
      final client = SSHClient(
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
      if (_closed) {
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
      terminal.write('\r\n[session closed]\r\n');
      status.value = SshStatus.closed;
    } catch (e) {
      if (!_closed) {
        terminal.write('\r\n[error] $e\r\n');
        status.value = SshStatus.error;
      }
    } finally {
      metrics.stop();
      _client?.close();
    }
  }

  void close() {
    _closed = true;
    metrics.stop();
    _session?.close();
    _client?.close();
  }
}
