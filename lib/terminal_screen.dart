import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

class TerminalScreen extends StatefulWidget {
  const TerminalScreen({
    super.key,
    required this.host,
    required this.port,
    required this.username,
    required this.password,
  });

  final String host;
  final int port;
  final String username;
  final String password;

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final terminal = Terminal(maxLines: 10000);
  SSHClient? _client;
  SSHSession? _session;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    terminal.write('Connecting to ${widget.host}:${widget.port}...\r\n');
    try {
      final socket = await SSHSocket.connect(
        widget.host,
        widget.port,
        timeout: const Duration(seconds: 10),
      );
      final client = SSHClient(
        socket,
        username: widget.username,
        onPasswordRequest: () => widget.password,
      );
      _client = client;

      final session = await client.shell(
        pty: SSHPtyConfig(
          width: terminal.viewWidth,
          height: terminal.viewHeight,
        ),
      );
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
      terminal.write('\r\n[error] $e\r\n');
    } finally {
      _client?.close();
    }
  }

  @override
  void dispose() {
    _session?.close();
    _client?.close();
    super.dispose();
  }

  Widget _key(String label, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        child: Text(label),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.username}@${widget.host}'),
        toolbarHeight: 40,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: TerminalView(terminal, autofocus: true),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _key('Esc', () => terminal.keyInput(TerminalKey.escape)),
                  _key('Tab', () => terminal.keyInput(TerminalKey.tab)),
                  _key('^C',
                      () => terminal.keyInput(TerminalKey.keyC, ctrl: true)),
                  _key('^D',
                      () => terminal.keyInput(TerminalKey.keyD, ctrl: true)),
                  _key('←', () => terminal.keyInput(TerminalKey.arrowLeft)),
                  _key('↑', () => terminal.keyInput(TerminalKey.arrowUp)),
                  _key('↓', () => terminal.keyInput(TerminalKey.arrowDown)),
                  _key('→', () => terminal.keyInput(TerminalKey.arrowRight)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
