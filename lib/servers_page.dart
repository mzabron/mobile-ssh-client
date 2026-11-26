import 'package:flutter/material.dart';

import 'ai/agent_sheet.dart';
import 'alert_settings_screen.dart';
import 'alerts.dart';
import 'server_metrics.dart';
import 'server_screen.dart';
import 'ssh_connection.dart';
import 'theme.dart';
import 'ui.dart';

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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Servers',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AgentButton(),
              const SizedBox(width: 8),
              BoxIconButton(
                icon: const AppIcon('plus', size: 18),
                tooltip: 'New server',
                onPressed: onAdd,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Expanded(
          child: connections.isEmpty
              ? _empty()
              : DecoratedBox(
                  decoration: topBorder,
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: connections.length,
                    itemBuilder: (context, i) => ServerRow(
                      connection: connections[i],
                      onRemove: onRemove,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No servers yet', style: AppText.bodyMedium),
              const SizedBox(height: 4),
              const Text('Add a server to open an SSH session',
                  style: AppText.caption, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              SizedBox(
                width: 200,
                child: PrimaryButton(label: 'New server', onPressed: onAdd),
              ),
            ],
          ),
        ),
      );
}

class ServerRow extends StatelessWidget {
  const ServerRow(
      {super.key, required this.connection, required this.onRemove});

  final SshConnection connection;
  final void Function(SshConnection) onRemove;

  bool _over(AlertKind kind, double? value) {
    final rule = connection.alertSettings[kind];
    return value != null && rule.enabled && value >= rule.threshold!;
  }

  Future<void> _confirmRemove(BuildContext context) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${connection.title}?'),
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
            style: TextButton.styleFrom(foregroundColor: AppColors.crit),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (remove == true) onRemove(connection);
  }

  @override
  Widget build(BuildContext context) {
    final conn = connection;
    return ListenableBuilder(
      listenable: Listenable.merge(
          [conn.status, conn.metrics.metrics, conn.alertSettings]),
      builder: (context, _) {
        final status = conn.status.value;
        final m =
            status == SshStatus.connected ? conn.metrics.metrics.value : null;
        final cpuHigh = _over(AlertKind.highCpu, m?.cpuPercent);
        final ramHigh =
            _over(AlertKind.highMemory, m == null ? null : m.memFraction * 100);
        final dot = switch (status) {
          SshStatus.connected =>
            cpuHigh || ramHigh ? AppColors.warn : AppColors.ok,
          SshStatus.error => AppColors.crit,
          _ => AppColors.idle,
        };

        return InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ServerScreen(connection: conn),
          )),
          child: Container(
            height: 72,
            padding: const EdgeInsets.only(left: 20, right: 4),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatusDot(dot),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(conn.host,
                                style: AppText.bodyMedium,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${conn.username}@${conn.host}:${conn.port}',
                          style: AppText.mono12,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _stats(status, m, cpuHigh, ramHigh),
                MoreMenuButton(
                  tooltip: 'Server actions',
                  items: [
                    MoreMenuItem(
                      'Alert settings',
                      () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => AlertSettingsScreen(connection: conn),
                      )),
                    ),
                    conn.isActive
                        ? MoreMenuItem('Disconnect', conn.disconnect)
                        : MoreMenuItem('Connect', conn.connect),
                    MoreMenuItem('Remove server', () => _confirmRemove(context),
                        destructive: true),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _stats(
      SshStatus status, ServerMetrics? m, bool cpuHigh, bool ramHigh) {
    final label = switch (status) {
      SshStatus.connecting => 'Connecting…',
      SshStatus.closed => 'Disconnected',
      SshStatus.error => 'Connection failed',
      SshStatus.connected => null,
    };
    if (label != null) return Text(label, style: AppText.caption);
    if (m == null) return const SizedBox.shrink();

    TextStyle metric(bool high) =>
        AppText.mono11.copyWith(color: high ? AppColors.warn : null);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(formatUptimeShort(m.uptime), style: AppText.meta),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              m.cpuPercent == null
                  ? 'cpu –'
                  : 'cpu ${m.cpuPercent!.toStringAsFixed(0)}%',
              style: metric(cpuHigh),
            ),
            const SizedBox(width: 8),
            Text('ram ${(m.memFraction * 100).toStringAsFixed(0)}%',
                style: metric(ramHigh)),
          ],
        ),
      ],
    );
  }
}

String formatUptimeShort(Duration d) {
  if (d.inDays >= 7) return '${d.inDays}d';
  if (d.inDays > 0) return '${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}m';
  return '${d.inMinutes}m';
}
