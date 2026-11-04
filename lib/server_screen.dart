import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import 'metrics_tab.dart';
import 'ssh_connection.dart';

class ServerScreen extends StatelessWidget {
  const ServerScreen({super.key, required this.connection});

  final SshConnection connection;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(connection.title),
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.terminal), text: 'Terminal'),
            Tab(icon: Icon(Icons.monitor_heart), text: 'Metrics'),
          ]),
        ),
        body: SafeArea(
          child: TabBarView(
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _TerminalTab(terminal: connection.terminal),
              MetricsTab(poller: connection.metrics, status: connection.status),
            ],
          ),
        ),
      ),
    );
  }
}

class _TerminalTab extends StatelessWidget {
  const _TerminalTab({required this.terminal});

  final Terminal terminal;

  Widget _key(String label, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        child: Text(label),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: TerminalView(
            terminal,
            autofocus: true,
            hardwareKeyboardOnly:
                defaultTargetPlatform == TargetPlatform.windows,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _key('Esc', () => terminal.keyInput(TerminalKey.escape)),
              _key('Tab', () => terminal.keyInput(TerminalKey.tab)),
              _key('^C', () => terminal.keyInput(TerminalKey.keyC, ctrl: true)),
              _key('^D', () => terminal.keyInput(TerminalKey.keyD, ctrl: true)),
              _key('←', () => terminal.keyInput(TerminalKey.arrowLeft)),
              _key('↑', () => terminal.keyInput(TerminalKey.arrowUp)),
              _key('↓', () => terminal.keyInput(TerminalKey.arrowDown)),
              _key('→', () => terminal.keyInput(TerminalKey.arrowRight)),
            ],
          ),
        ),
      ],
    );
  }
}
