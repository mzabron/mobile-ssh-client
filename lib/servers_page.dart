import 'package:flutter/material.dart';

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
            subtitle: Text('${conn.host}:${conn.port} · ${status.name}'),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Disconnect',
              onPressed: () => onRemove(conn),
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
