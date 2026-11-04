import 'package:flutter/material.dart';

import 'alert_monitor.dart';
import 'alerts.dart';
import 'connect_screen.dart';
import 'logs_page.dart';
import 'servers_page.dart';
import 'ssh_connection.dart';
import 'theme.dart';
import 'ui.dart';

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
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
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
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: _log,
        builder: (context, _) => _TabBar(
          selected: _page,
          unread: _log.unread,
          onSelected: _selectPage,
        ),
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.selected,
    required this.unread,
    required this.onSelected,
  });

  final int selected;
  final int unread;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 8),
          child: Row(
            children: [
              _item(0, 'servers', 'Servers'),
              _item(1, 'logs', 'Logs', badge: unread),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(int index, String icon, String label, {int badge = 0}) {
    final color =
        index == selected ? AppColors.textPrimary : AppColors.textSecondary;
    return Expanded(
      child: InkWell(
        onTap: () => onSelected(index),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Badge(
              isLabelVisible: badge > 0,
              label: Text('$badge'),
              backgroundColor: AppColors.crit,
              textColor: AppColors.textPrimary,
              child: AppIcon(icon, size: 22, color: color),
            ),
            const SizedBox(height: 4),
            Text(label, style: AppText.navLabel.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}
