import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import 'ai/agent_sheet.dart';
import 'alert_settings_screen.dart';
import 'metrics_tab.dart';
import 'ssh_connection.dart';
import 'theme.dart';
import 'ui.dart';

class ServerScreen extends StatelessWidget {
  const ServerScreen(
      {super.key, required this.connection, this.initialTab = 0});

  final SshConnection connection;
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        body: Column(
          children: [
            _HostHeader(connection: connection),
            Expanded(
              child: SafeArea(
                top: false,
                child: TabBarView(
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _TerminalTab(terminal: connection.terminal),
                    MetricsTab(connection: connection),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HostHeader extends StatelessWidget {
  const _HostHeader({required this.connection});

  final SshConnection connection;

  static const _statusLabels = {
    SshStatus.connecting: 'connecting',
    SshStatus.connected: 'connected',
    SshStatus.closed: 'disconnected',
    SshStatus.error: 'error',
  };

  @override
  Widget build(BuildContext context) {
    final conn = connection;
    return ValueListenableBuilder(
      valueListenable: conn.status,
      builder: (context, status, _) {
        final dot = switch (status) {
          SshStatus.connected => AppColors.ok,
          SshStatus.error => AppColors.crit,
          _ => AppColors.idle,
        };
        return Column(
          children: [
            TopBar(
              title: conn.host,
              subtitle: Row(
                children: [
                  StatusDot(dot),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${conn.username}@${conn.host} · ${_statusLabels[status]}',
                      style: AppText.mono11,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              actions: [
                const AgentButton(compact: true),
                MoreMenuButton(
                  tooltip: 'Server actions',
                  items: [
                    conn.isActive
                        ? MoreMenuItem('Disconnect', conn.disconnect)
                        : MoreMenuItem('Connect', conn.connect),
                    MoreMenuItem(
                      'Alert settings',
                      () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => AlertSettingsScreen(connection: conn),
                      )),
                    ),
                  ],
                ),
              ],
            ),
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: EdgeInsets.symmetric(horizontal: 20),
              labelPadding: EdgeInsets.only(right: 24),
              labelStyle: AppText.tab,
              unselectedLabelStyle: AppText.tab,
              labelColor: AppColors.textPrimary,
              unselectedLabelColor: AppColors.textSecondary,
              indicatorSize: TabBarIndicatorSize.label,
              indicator: UnderlineTabIndicator(
                borderSide: BorderSide(color: AppColors.textPrimary, width: 2),
              ),
              dividerColor: AppColors.border,
              overlayColor: WidgetStatePropertyAll(Colors.transparent),
              tabs: [
                Tab(height: 36, text: 'Terminal'),
                Tab(height: 36, text: 'Metrics'),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _TerminalTab extends StatelessWidget {
  const _TerminalTab({required this.terminal});

  final Terminal terminal;

  Widget _key(String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 30,
              constraints: const BoxConstraints(minWidth: 28),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              child: Text(label,
                  style: AppText.mono12.copyWith(color: AppColors.textPrimary)),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: TerminalView(
            terminal,
            autofocus: true,
            theme: terminalTheme,
            textStyle: terminalStyle,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            hardwareKeyboardOnly:
                defaultTargetPlatform == TargetPlatform.windows,
          ),
        ),
        Container(
          height: 47,
          decoration: topBorder,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              _key('esc', () => terminal.keyInput(TerminalKey.escape)),
              _key('tab', () => terminal.keyInput(TerminalKey.tab)),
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
