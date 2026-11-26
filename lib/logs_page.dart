import 'dart:async';

import 'package:flutter/material.dart';

import 'ai/agent_sheet.dart';
import 'alerts.dart';
import 'theme.dart';
import 'ui.dart';

class LogsPage extends StatefulWidget {
  const LogsPage({super.key, required this.log});

  final AlertLog log;

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  static const _filters = <AlertSeverity?>[
    null,
    AlertSeverity.critical,
    AlertSeverity.warning,
    AlertSeverity.info,
  ];
  static const _labels = ['All', 'Critical', 'Warning', 'Info'];

  int _filter = 0;
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.log,
      builder: (context, _) {
        final all = widget.log.events;
        int count(AlertSeverity? s) =>
            s == null ? all.length : all.where((e) => e.severity == s).length;
        final severity = _filters[_filter];
        final events = all
            .where((e) => severity == null || e.severity == severity)
            .toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Logs',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AgentButton(),
                  const SizedBox(width: 8),
                  BoxIconButton(
                    icon: const Icon(Icons.delete_outline,
                        size: 18, color: AppColors.textPrimary),
                    tooltip: 'Clear logs',
                    onPressed: all.isEmpty ? null : widget.log.clear,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextTabs(
              tabs: [
                for (var i = 0; i < _filters.length; i++)
                  TextTab(_labels[i], count: count(_filters[i])),
              ],
              selected: _filter,
              onSelected: (i) => setState(() => _filter = i),
            ),
            Expanded(
              child: events.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(40),
                        child: Text(
                          all.isEmpty
                              ? 'No alerts yet.\nEvents from connected servers will show up here.'
                              : 'No ${_labels[_filter].toLowerCase()} alerts.',
                          style: AppText.caption,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: _grouped(events),
                    ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _grouped(List<AlertEvent> events) {
    final now = DateTime.now();
    final widgets = <Widget>[];
    DateTime? currentDay;
    var groupStart = 0;
    for (var i = 0; i <= events.length; i++) {
      final day = i < events.length ? _day(events[i].time) : null;
      if (day != currentDay) {
        if (currentDay != null) {
          final group = events.sublist(groupStart, i);
          widgets
            ..add(_GroupHeader(
                label: _dayLabel(currentDay, now), count: group.length))
            ..add(DecoratedBox(
              decoration: topBorder,
              child: Column(
                children: [
                  for (final e in group) _EventRow(event: e, now: now)
                ],
              ),
            ));
        }
        currentDay = day;
        groupStart = i;
      }
    }
    return widgets;
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  static String _dayLabel(DateTime day, DateTime now) {
    final today = _day(now);
    if (day == today) return 'Today';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${day.year}-${two(day.month)}-${two(day.day)}';
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.section)),
          Text(count == 1 ? '1 event' : '$count events', style: AppText.small),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.now});

  final AlertEvent event;
  final DateTime now;

  Color get _dot {
    if (event.kind == AlertKind.connected ||
        event.kind == AlertKind.disconnected) {
      return AppColors.idle;
    }
    return switch (event.severity) {
      AlertSeverity.critical => AppColors.crit,
      AlertSeverity.warning => AppColors.warn,
      AlertSeverity.info => AppColors.ok,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: 18, child: Center(child: StatusDot(_dot))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: AppText.bodyMedium),
                const SizedBox(height: 3),
                Text(event.server, style: AppText.mono12),
                if (event.message != null) ...[
                  const SizedBox(height: 3),
                  Text(event.message!, style: AppText.caption),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(_relative(event.time), style: AppText.small),
        ],
      ),
    );
  }

  String _relative(DateTime t) {
    final sameDay =
        t.year == now.year && t.month == now.month && t.day == now.day;
    if (!sameDay) {
      String two(int v) => v.toString().padLeft(2, '0');
      return '${two(t.hour)}:${two(t.minute)}';
    }
    final d = now.difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inHours < 1) return '${d.inMinutes}m';
    final minutes = d.inMinutes % 60;
    return minutes == 0 ? '${d.inHours}h' : '${d.inHours}h ${minutes}m';
  }
}
