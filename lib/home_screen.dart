import 'package:flutter/material.dart';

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
  int _page = 0;

  @override
  void dispose() {
    for (final c in _connections) {
      c.close();
    }
    super.dispose();
  }

  Future<void> _addServer() async {
    final conn = await Navigator.of(context).push<SshConnection>(
      MaterialPageRoute(builder: (_) => const ConnectScreen()),
    );
    if (conn == null || !mounted) return;
    setState(() => _connections.add(conn));
    conn.connect();
  }

  void _removeServer(SshConnection conn) {
    conn.close();
    setState(() => _connections.remove(conn));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_page == 0 ? 'Servers' : 'Logs')),
      body: IndexedStack(
        index: _page,
        children: [
          ServersPage(
            connections: _connections,
            onAdd: _addServer,
            onRemove: _removeServer,
          ),
          const LogsPage(),
        ],
      ),
      floatingActionButton: _page == 0
          ? FloatingActionButton(
              onPressed: _addServer,
              tooltip: 'New server',
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _page,
        onDestinationSelected: (i) => setState(() => _page = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dns), label: 'Servers'),
          NavigationDestination(icon: Icon(Icons.notifications), label: 'Logs'),
        ],
      ),
    );
  }
}
