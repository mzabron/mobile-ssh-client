import 'package:flutter/material.dart';

import 'app_state.dart';
import 'connect_screen.dart';
import 'logs_page.dart';
import 'servers_page.dart';
import 'settings_page.dart';
import 'ssh_connection.dart';
import 'theme.dart';
import 'ui.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _addServer(BuildContext context) async {
    final state = AppScope.read(context);
    final conn = await Navigator.of(context).push<SshConnection>(
      MaterialPageRoute(builder: (_) => const ConnectScreen()),
    );
    if (conn != null) state.addConnection(conn);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ValueListenableBuilder(
      valueListenable: state.homePage,
      builder: (context, page, _) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: page.index,
            children: [
              ServersPage(
                connections: state.connections,
                onAdd: () => _addServer(context),
                onRemove: state.removeConnection,
              ),
              LogsPage(log: state.log),
              const SettingsPage(),
            ],
          ),
        ),
        bottomNavigationBar: ListenableBuilder(
          listenable: state.log,
          builder: (context, _) => _TabBar(
            selected: page,
            unread: state.log.unread,
            onSelected: (p) => state.homePage.value = p,
          ),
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

  final HomePage selected;
  final int unread;
  final ValueChanged<HomePage> onSelected;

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
              _item(HomePage.servers, 'Servers',
                  (c) => AppIcon('servers', size: 22, color: c)),
              _item(HomePage.logs, 'Logs',
                  (c) => AppIcon('logs', size: 22, color: c),
                  badge: unread),
              _item(HomePage.settings, 'Settings',
                  (c) => Icon(Icons.settings_outlined, size: 22, color: c)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(HomePage page, String label, Widget Function(Color) icon,
      {int badge = 0}) {
    final color =
        page == selected ? AppColors.textPrimary : AppColors.textSecondary;
    return Expanded(
      child: InkWell(
        onTap: () => onSelected(page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Badge(
              isLabelVisible: badge > 0,
              label: Text('$badge'),
              backgroundColor: AppColors.crit,
              textColor: AppColors.textPrimary,
              child: icon(color),
            ),
            const SizedBox(height: 4),
            Text(label, style: AppText.navLabel.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}
