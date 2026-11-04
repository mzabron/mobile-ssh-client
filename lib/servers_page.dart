import 'package:flutter/material.dart';

import 'alert_settings_screen.dart';
import 'server_screen.dart';
import 'ssh_connection.dart';

class ServersPage extends StatelessWidget {
  const ServersPage({
    super.key,
    required this.connections,
    required this.onAdd,
    required this.onRemove,
  });

  final List<SshConnection> connections;
  final VoidCallback onAdd;
  final void Function(SshConnection) onRemove;

  static const _statusColors = {
    SshStatus.connecting: Colors.amber,
    SshStatus.connected: Colors.green,
    SshStatus.closed: Colors.grey,
    SshStatus.error: Colors.red,
  };

  static const _statusLabels = {
    SshStatus.connecting: 'connecting',
    SshStatus.connected: 'connected',
    SshStatus.closed: 'disconnected',
    SshStatus.error: 'error',
  };

  Future<void> _confirmRemove(BuildContext context, SshConnection conn) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${conn.title}?'),
        content: const Text(
            'The server will be disconnected and removed from the list, '
            'together with its terminal history and alert settings.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (remove == true) onRemove(conn);
  }

  @override
  Widget build(BuildContext context) {
    if (connections.isEmpty) {
      return Center(
        child: FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add),
          label: const Text('New server'),
        ),
      );
    }
    return ListView.builder(
      itemCount: connections.length,
      itemBuilder: (context, i) {
        final conn = connections[i];
        return ValueListenableBuilder(
          valueListenable: conn.status,
          builder: (context, status, _) => ListTile(
            leading: Icon(Icons.circle, size: 14, color: _statusColors[status]),
            title: Text(conn.title),
            subtitle:
                Text('${conn.host}:${conn.port} · ${_statusLabels[status]}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.tune),
                  tooltip: 'Alert settings',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AlertSettingsScreen(connection: conn),
                    ),
                  ),
                ),
                if (conn.isActive)
                  IconButton(
                    icon: const Icon(Icons.link_off),
                    tooltip: 'Disconnect',
                    onPressed: conn.disconnect,
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.link),
                    tooltip: 'Connect',
                    onPressed: conn.connect,
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Remove server',
                  onPressed: () => _confirmRemove(context, conn),
                ),
              ],
            ),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ServerScreen(connection: conn),
            )),
          ),
        );
      },
    );
  }
}
