import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:xterm/xterm.dart';

class SshTab {
  SshTab({
    required this.host,
    required this.port,
    required this.username,
    required this.password,
  });

  final String host;
  final int port;
  final String username;
  final String password;

  final terminal = Terminal(maxLines: 10000);
  SSHClient? _client;
  SSHSession? _session;
  bool _closed = false;

  String get title => '$username@$host';

  Future<void> connect() async {
    terminal.write('Connecting to $host:$port...\r\n');
    try {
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
        onPasswordRequest: () => password,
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
    } catch (e) {
      if (!_closed) terminal.write('\r\n[error] $e\r\n');
    } finally {
      _client?.close();
    }
  }

  void close() {
    _closed = true;
    _session?.close();
    _client?.close();
  }
}
