import 'package:flutter/material.dart';

import '../alerts.dart';
import '../app_state.dart';
import '../metrics_collector.dart';
import '../server_screen.dart';
import '../ssh_connection.dart';
import 'agent.dart';
import 'agent_sheet.dart';
import 'ai_settings.dart';
import 'command_policy.dart';

class AgentTools {
  AgentTools({required this.state, required this.agent});

  final AppState state;
  final AiAgent agent;

  static Map<String, dynamic> _fn(
    String name,
    String description, [
    Map<String, dynamic> properties = const {},
    List<String> required = const [],
  ]) =>
      {
        'type': 'function',
        'function': {
          'name': name,
          'description': description,
          'parameters': {
            'type': 'object',
            'properties': properties,
            'required': required,
          },
        },
      };

  static const _server = {
    'type': 'string',
    'description':
        'Server as shown in the app: host, user@host or user@host:port.',
  };

  final declarations = [
    _fn('list_servers',
        'Lists servers added in the app with their connection status and OS.'),
    _fn(
      'get_metrics',
      'Current resources of one server from the Metrics tab: CPU, memory, '
          'disks, load, network, uptime and top processes.',
      {'server': _server},
      ['server'],
    ),
    _fn(
        'compare_servers',
        'Current CPU, memory, disk and load of all connected servers at once. '
            'Use it to compare servers.'),
    _fn(
      'open_server',
      'Opens a server in the app on the Terminal or Metrics tab.',
      {
        'server': _server,
        'tab': {
          'type': 'string',
          'enum': ['terminal', 'metrics'],
        },
      },
      ['server', 'tab'],
    ),
    _fn(
      'open_page',
      'Opens a main page of the app.',
      {
        'page': {
          'type': 'string',
          'enum': ['servers', 'logs', 'settings'],
        },
      },
      ['page'],
    ),
    _fn(
      'get_alerts',
      'Recent alerts from the Logs tab, newest first.',
      {
        'severity': {
          'type': 'string',
          'enum': ['all', 'critical', 'warning', 'info'],
        },
        'limit': {'type': 'integer', 'description': 'At most 50.'},
      },
    ),
    _fn(
      'run_command',
      'Runs one non-interactive shell command on a connected server and '
          'returns its output. Subject to the AI restrictions set by the user.',
      {
        'server': _server,
        'command': {'type': 'string'},
        'reason': {
          'type': 'string',
          'description': 'One short sentence for the user explaining why.',
        },
      },
      ['server', 'command'],
    ),
  ];

  String? osName(SshConnection c) => switch (c.metrics.os) {
        ServerOs.linux => 'Linux',
        ServerOs.windows => 'Windows',
        ServerOs.macos => 'macOS',
        _ => null,
      };

  Future<Map<String, dynamic>> execute(
      String name, Map<String, dynamic> args) async {
    try {
      return switch (name) {
        'list_servers' => _listServers(),
        'get_metrics' => _getMetrics(args),
        'compare_servers' => _compareServers(),
        'open_server' => _openServer(args),
        'open_page' => _openPage(args),
        'get_alerts' => _getAlerts(args),
        'run_command' => await _runCommand(args),
        _ => {'error': 'Unknown tool "$name".'},
      };
    } catch (e) {
      return {'error': '$e'};
    }
  }

  (SshConnection?, Map<String, dynamic>?) resolveServer(Object? query) {
    final q = (query is String ? query : '').trim().toLowerCase();
    if (q.isEmpty) return (null, {'error': 'No server given.'});
    final all = state.connections;
    bool exact(SshConnection c) =>
        c.title.toLowerCase() == q ||
        '${c.title}:${c.port}'.toLowerCase() == q ||
        c.host.toLowerCase() == q;
    var matches = all.where(exact).toList();
    if (matches.isEmpty) {
      matches = all
          .where((c) => '${c.title}:${c.port}'.toLowerCase().contains(q))
          .toList();
    }
    if (matches.length == 1) return (matches.single, null);
    final known = all.map((c) => c.title).join(', ');
    if (matches.isEmpty) {
      return (
        null,
        {
          'error': 'No server matches "$query".',
          'known_servers': known.isEmpty ? 'none' : known,
        }
      );
    }
    return (
      null,
      {
        'error': '"$query" matches several servers – ask the user which one.',
        'matches': matches.map((c) => '${c.title}:${c.port}').toList(),
      }
    );
  }

  Map<String, dynamic> _listServers() {
    agent.update(agent.addStep('Listed servers'), state: AgentStepState.done);
    return {
      'servers': [
        for (final c in state.connections)
          {
            'server': c.title,
            'port': c.port,
            'status': c.status.value.name,
            if (osName(c) != null) 'os': osName(c),
          },
      ],
    };
  }

  Map<String, dynamic> _getMetrics(Map<String, dynamic> args) {
    final (conn, error) = resolveServer(args['server']);
    if (conn == null) return error!;
    agent.update(agent.addStep('Checked metrics', server: conn.title),
        state: AgentStepState.done);
    return _metricsOf(conn, detailed: true);
  }

  Map<String, dynamic> _compareServers() {
    final connected = state.connections
        .where((c) => c.status.value == SshStatus.connected)
        .toList();
    agent.update(
        agent.addStep('Compared ${connected.length} connected servers'),
        state: AgentStepState.done);
    return {
      'servers': [for (final c in connected) _metricsOf(c, detailed: false)],
      if (connected.length < state.connections.length)
        'not_connected': [
          for (final c in state.connections)
            if (c.status.value != SshStatus.connected) c.title,
        ],
    };
  }

  Map<String, dynamic> _metricsOf(SshConnection c, {required bool detailed}) {
    final m = c.metrics.metrics.value;
    final base = {
      'server': c.title,
      'status': c.status.value.name,
      if (osName(c) != null) 'os': osName(c),
    };
    if (c.status.value != SshStatus.connected) {
      return {...base, 'note': 'Not connected – no live metrics.'};
    }
    if (m == null) {
      return {
        ...base,
        'note': c.metrics.error.value ?? 'Metrics are still loading.',
      };
    }
    double r(double v) => (v * 10).round() / 10;
    double gb(int kb) => r(kb / 1024 / 1024);
    return {
      ...base,
      'cpu_percent': m.cpuPercent == null ? null : r(m.cpuPercent!),
      'memory': {
        'used_gb': gb(m.memUsedKb),
        'total_gb': gb(m.memTotalKb),
        'percent': r(m.memFraction * 100),
      },
      'disks': [
        for (final d in m.disks)
          {
            'mount': d.mount,
            'used_gb': gb(d.usedKb),
            'total_gb': gb(d.totalKb),
            'percent': r(d.fraction * 100),
          },
      ],
      if (m.load.isNotEmpty) 'load_average': m.load,
      'uptime_hours': r(m.uptime.inMinutes / 60),
      if (detailed) ...{
        'network_bytes_per_second': {'down': m.rxPerSec, 'up': m.txPerSec},
        'top_processes': [
          for (final p in m.processes)
            {'name': p.name, 'cpu_percent': p.cpu, 'memory_percent': p.mem},
        ],
        'updated_seconds_ago': DateTime.now().difference(m.updatedAt).inSeconds,
      },
    };
  }

  Map<String, dynamic> _openServer(Map<String, dynamic> args) {
    final (conn, error) = resolveServer(args['server']);
    if (conn == null) return error!;
    final tab = args['tab'] == 'terminal' ? 0 : 1;
    final nav = state.navigatorKey.currentState;
    agent.update(
        agent.addStep('Opened ${tab == 0 ? 'Terminal' : 'Metrics'}',
            server: conn.title),
        state: AgentStepState.done);
    if (nav == null) {
      return {'opened': false, 'note': 'Navigation unavailable.'};
    }
    nav.popUntil((r) => r.isFirst);
    state.homePage.value = HomePage.servers;
    nav.push(MaterialPageRoute(
      builder: (_) => ServerScreen(connection: conn, initialTab: tab),
    ));
    showAgentSheet(nav.context);
    return {'opened': true};
  }

  Map<String, dynamic> _openPage(Map<String, dynamic> args) {
    final page = HomePage.values.firstWhere((p) => p.name == args['page'],
        orElse: () => HomePage.servers);
    final nav = state.navigatorKey.currentState;
    agent.update(agent.addStep('Opened ${page.name}'),
        state: AgentStepState.done);
    if (nav == null) {
      return {'opened': false, 'note': 'Navigation unavailable.'};
    }
    nav.popUntil((r) => r.isFirst);
    state.homePage.value = page;
    showAgentSheet(nav.context);
    return {'opened': true};
  }

  Map<String, dynamic> _getAlerts(Map<String, dynamic> args) {
    final severity = AlertSeverity.values
        .where((s) => s.name == args['severity'])
        .firstOrNull;
    final limit = ((args['limit'] as num?)?.toInt() ?? 20).clamp(1, 50);
    final events = state.log.events
        .where((e) => severity == null || e.severity == severity)
        .take(limit)
        .toList();
    agent.update(agent.addStep('Read ${events.length} alerts'),
        state: AgentStepState.done);
    return {
      'alerts': [
        for (final e in events)
          {
            'time': e.time.toIso8601String(),
            'server': e.server,
            'severity': e.severity.name,
            'title': e.title,
            if (e.message != null) 'message': e.message,
          },
      ],
    };
  }

  Future<Map<String, dynamic>> _runCommand(Map<String, dynamic> args) async {
    final command = (args['command'] as String? ?? '').trim();
    final (conn, error) = resolveServer(args['server']);
    if (conn == null) return error!;
    final reason = args['reason'] as String?;
    final ai = state.ai;

    final verdict =
        classifyCommand(command, windows: conn.metrics.os == ServerOs.windows);
    final step = agent.addStep('Run command',
        server: conn.title,
        command: command,
        cls: verdict.commandClass,
        reason: reason);

    Map<String, dynamic> blocked(String message, {String key = 'blocked'}) {
      agent.update(step, state: AgentStepState.blocked, output: message);
      return {key: true, 'error': message};
    }

    if (!ai.commandsEnabled) {
      return blocked('Running commands is turned off in the AI restrictions.');
    }
    if (conn.status.value != SshStatus.connected) {
      return blocked('${conn.title} is not connected.', key: 'failed');
    }
    if (verdict.forbidden != null) {
      return blocked(
          'Always blocked: ${verdict.forbidden}. The app never lets the agent run this.');
    }
    if (verdict.interactive != null) {
      return blocked(
          'Interactive program (${verdict.interactive}) can\'t run here – '
          'use a non-interactive form.');
    }
    if (verdict.usesSudo && !ai.allowSudo) {
      return blocked('sudo is not allowed in the AI restrictions.');
    }
    final cls = verdict.commandClass;
    switch (ai.mode(cls)) {
      case CommandMode.blocked:
        return blocked(
            '${_capitalize(cls.label)} (${cls.letter}) commands are blocked in the AI restrictions.');
      case CommandMode.ask:
        final approved = await agent.requestApproval(step);
        if (!approved) {
          return blocked('The user rejected this command.', key: 'rejected');
        }
      case CommandMode.auto:
        break;
    }

    agent.update(step, state: AgentStepState.running);
    final CommandResult result;
    try {
      result = await conn.exec(command, maxBytes: 8 * 1024);
    } catch (e) {
      agent.update(step, state: AgentStepState.failed, output: '$e');
      return {'failed': true, 'error': '$e'};
    }
    final ok = !result.timedOut && (result.exitCode ?? 0) == 0;
    final preview = [result.stdout.trim(), result.stderr.trim()]
        .where((s) => s.isNotEmpty)
        .join('\n');
    agent.update(
      step,
      state: ok ? AgentStepState.done : AgentStepState.failed,
      output: result.timedOut
          ? 'Timed out.${preview.isEmpty ? '' : '\n$preview'}'
          : (preview.isEmpty ? 'exit ${result.exitCode ?? 0}' : preview),
    );
    return {
      'command_class': cls.label,
      'exit_code': result.exitCode,
      'stdout': result.stdout,
      if (result.stderr.isNotEmpty) 'stderr': result.stderr,
      if (result.timedOut) 'timed_out': true,
      if (result.truncated) 'truncated': true,
    };
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
