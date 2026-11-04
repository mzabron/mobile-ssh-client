import 'package:flutter/material.dart';

import 'alerts.dart';

class LogsPage extends StatefulWidget {
  const LogsPage({super.key, required this.log});

  final AlertLog log;

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  AlertSeverity? _filter;

  static const _labels = {
    AlertSeverity.critical: 'Critical',
    AlertSeverity.warning: 'Warning',
    AlertSeverity.info: 'Info',
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.log,
      builder: (context, _) {
        final events = widget.log.events
            .where((e) => _filter == null || e.severity == _filter)
            .toList();
        return Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  _chip('All', null),
                  for (final s in _labels.keys) _chip(_labels[s]!, s),
                ],
              ),
            ),
            Expanded(
              child: events.isEmpty
                  ? Center(
                      child: Text(
                        widget.log.events.isEmpty
                            ? 'No alerts yet.\nEvents from connected servers will show up here.'
                            : 'No ${_labels[_filter]!.toLowerCase()} alerts.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.separated(
                      itemCount: events.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) => _AlertTile(event: events[i]),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _chip(String label, AlertSeverity? severity) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _filter == severity,
          onSelected: (_) => setState(() => _filter = severity),
        ),
      );
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.event});

  final AlertEvent event;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (event.severity) {
      AlertSeverity.critical => (Icons.error, Colors.red),
      AlertSeverity.warning => (Icons.warning_amber, Colors.amber),
      AlertSeverity.info => (Icons.info_outline, Colors.lightBlue),
    };
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(event.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (event.message != null) Text(event.message!),
          Text(
            '${event.server} · ${_time(event.time)}',
            style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }

  static String _time(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    final clock = '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    final now = DateTime.now();
    if (t.year == now.year && t.month == now.month && t.day == now.day) {
      return clock;
    }
    return '${t.year}-${two(t.month)}-${two(t.day)} $clock';
  }
}
