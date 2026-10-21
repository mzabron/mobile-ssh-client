import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import 'connect_screen.dart';
import 'ssh_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _tabs = <SshTab>[];
  int _current = 0;

  @override
  void dispose() {
    for (final tab in _tabs) {
      tab.close();
    }
    super.dispose();
  }

  Future<void> _newTab() async {
    final tab = await Navigator.of(context).push<SshTab>(
      MaterialPageRoute(builder: (_) => const ConnectScreen()),
    );
    if (tab == null || !mounted) return;
    setState(() {
      _tabs.add(tab);
      _current = _tabs.length - 1;
    });
    tab.connect();
  }

  void _closeTab(int i) {
    _tabs[i].close();
    setState(() {
      _tabs.removeAt(i);
      if (i < _current || _current >= _tabs.length) {
        _current = math.max(0, _current - 1);
      }
    });
  }

  Widget _key(String label, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        child: Text(label),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        titleSpacing: 4,
        title: SizedBox(
          height: 48,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _tabs.length,
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: InputChip(
                label: Text(_tabs[i].title),
                selected: i == _current,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _current = i),
                onDeleted: () => _closeTab(i),
              ),
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New connection',
            onPressed: _newTab,
          ),
        ],
      ),
      body: SafeArea(
        child: _tabs.isEmpty
            ? Center(
                child: FilledButton.icon(
                  onPressed: _newTab,
                  icon: const Icon(Icons.add),
                  label: const Text('New connection'),
                ),
              )
            : _buildTerminal(_tabs[_current]),
      ),
    );
  }

  Widget _buildTerminal(SshTab tab) {
    final terminal = tab.terminal;
    return Column(
      children: [
        Expanded(
          child: TerminalView(terminal, key: ObjectKey(tab), autofocus: true),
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
