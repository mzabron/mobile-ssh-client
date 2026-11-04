import 'package:flutter/material.dart';

import 'alert_monitor.dart';
import 'alerts.dart';
import 'connect_screen.dart';
import 'logs_page.dart';
import 'servers_page.dart';
import 'ssh_connection.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _connections = <SshConnection>[];
  final _monitors = <SshConnection, AlertMonitor>{};
  final _log = AlertLog();
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _log.addListener(_markReadIfVisible);
  }

  @override
  void dispose() {
    for (final m in _monitors.values) {
      m.dispose();
    }
    for (final c in _connections) {
      c.disconnect();
    }
    _log.dispose();
    super.dispose();
  }

  void _markReadIfVisible() {
    if (_page == 1) _log.markAllRead();
  }

  Future<void> _addServer() async {
    final conn = await Navigator.of(context).push<SshConnection>(
      MaterialPageRoute(builder: (_) => const ConnectScreen()),
    );
    if (conn == null || !mounted) return;
    _monitors[conn] = AlertMonitor.forConnection(conn, _log);
    setState(() => _connections.add(conn));
    conn.connect();
  }

  void _removeServer(SshConnection conn) {
    conn.disconnect();
    _monitors.remove(conn)?.dispose();
    setState(() => _connections.remove(conn));
  }

  void _selectPage(int i) {
    setState(() => _page = i);
    _markReadIfVisible();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_page == 0 ? 'Servers' : 'Logs'),
        actions: [
          if (_page == 1)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              tooltip: 'Clear logs',
              onPressed: _log.clear,
            ),
        ],
      ),
      body: IndexedStack(
        index: _page,
        children: [
          ServersPage(
            connections: _connections,
            onAdd: _addServer,
            onRemove: _removeServer,
          ),
          LogsPage(log: _log),
        ],
      ),
      floatingActionButton: _page == 0
          ? FloatingActionButton(
              onPressed: _addServer,
              tooltip: 'New server',
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: ListenableBuilder(
        listenable: _log,
        builder: (context, _) => NavigationBar(
          selectedIndex: _page,
          onDestinationSelected: _selectPage,
          destinations: [
            const NavigationDestination(
                icon: Icon(Icons.dns), label: 'Servers'),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: _log.unread > 0,
                label: Text('${_log.unread}'),
                child: const Icon(Icons.notifications),
              ),
              label: 'Logs',
            ),
          ],
        ),
      ),
    );
  }
}
