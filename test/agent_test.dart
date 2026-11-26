import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/ai/agent.dart';
import 'package:mobile_ssh_client/ai/ai_settings.dart';
import 'package:mobile_ssh_client/ai/command_policy.dart';
import 'package:mobile_ssh_client/ai/chat_clients.dart';
import 'package:mobile_ssh_client/app_state.dart';
import 'package:mobile_ssh_client/server_metrics.dart';
import 'package:mobile_ssh_client/ssh_connection.dart';

class FakeModel implements ChatModel {
  @override
  Future<List<String>> listModels() async => const [];

  FakeModel(this.replies);

  final List<Map<String, dynamic>> replies;
  final requests = <List<Map<String, dynamic>>>[];

  @override
  Future<Map<String, dynamic>> complete(
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools,
  ) async {
    requests.add(List.of(messages));
    if (replies.isEmpty) return {'role': 'assistant', 'content': 'done'};
    return replies.removeAt(0);
  }
}

Map<String, dynamic> call(String name, Map<String, dynamic> args,
        {String id = 'c1'}) =>
    {
      'role': 'assistant',
      'content': null,
      'tool_calls': [
        {
          'id': id,
          'type': 'function',
          'function': {'name': name, 'arguments': jsonEncode(args)},
          'extra_content': {
            'google': {'thought_signature': 'sig-$id'},
          },
        },
      ],
    };

Map<String, dynamic> answer(String text) =>
    {'role': 'assistant', 'content': text};

SshConnection server(String host, {double mem = 0.5, bool connected = true}) {
  final c = SshConnection(host: host, port: 22, username: 'root');
  if (connected) {
    c.status.value = SshStatus.connected;
    c.metrics.metrics.value = ServerMetrics(
      updatedAt: DateTime.now(),
      cpuPercent: 20,
      memTotalKb: 1000000,
      memAvailableKb: (1000000 * (1 - mem)).round(),
      disks: const [],
      load: const [0.5, 0.4, 0.3],
      uptime: const Duration(hours: 5),
      rxPerSec: 0,
      txPerSec: 0,
      processes: const [],
    );
  }
  return c;
}

void main() {
  late AppState state;
  late FakeModel model;

  void setUpAgent(List<Map<String, dynamic>> replies, {bool withKey = true}) {
    model = FakeModel(replies);
    state = AppState(chatModel: (_) => model);
    if (withKey) state.ai.setApiKey('test-key');
  }

  Map<String, dynamic> lastToolResult() => jsonDecode(model.requests.last
      .lastWhere((m) => m['role'] == 'tool')['content'] as String);

  test('without an API key the agent explains what to do', () async {
    setUpAgent([], withKey: false);
    await state.agent.send('hi');
    expect(model.requests, isEmpty);
    expect(state.agent.entries.last.kind, EntryKind.error);
    expect(state.agent.entries.last.text, contains('API key'));
  });

  test('compare_servers feeds metrics back and the answer is shown', () async {
    setUpAgent([
      call('compare_servers', {}),
      answer('prod uses the most memory.'),
    ]);
    state.connections
      ..add(server('prod', mem: 0.9))
      ..add(server('staging', mem: 0.3));

    await state.agent.send('which server uses the most RAM?');

    final result = lastToolResult();
    final servers = result['servers'] as List;
    expect(servers.map((s) => s['server']), ['root@prod', 'root@staging']);
    expect(servers.first['memory']['percent'], 90);
    expect(state.agent.entries.last.text, 'prod uses the most memory.');
    expect(state.agent.busy, isFalse);
  });

  test('the model reply is echoed back verbatim, with a matching tool id',
      () async {
    final first = call('list_servers', {}, id: 'abc');
    setUpAgent([first, answer('ok')]);
    await state.agent.send('list');

    final second = model.requests.last;
    final assistant = second.firstWhere((m) => m['role'] == 'assistant');
    expect(identical(assistant, first), isTrue);
    expect(second.last['role'], 'tool');
    expect(second.last['tool_call_id'], 'abc');
    expect(second.first['role'], 'system');
  });

  test('unknown or ambiguous servers return an error to the model', () async {
    setUpAgent([
      call('get_metrics', {'server': 'web'}),
      answer('?')
    ]);
    state.connections
      ..add(server('web-1'))
      ..add(server('web-2'));
    await state.agent.send('metrics of web');
    expect(lastToolResult()['error'], contains('several servers'));
  });

  group('run_command restrictions', () {
    Future<Map<String, dynamic>> run(String command,
        {void Function(AiSettings)? configure, bool connected = true}) async {
      setUpAgent([
        call('run_command', {'server': 'prod', 'command': command}),
        answer('done'),
      ]);
      configure?.call(state.ai);
      state.connections.add(server('prod', connected: connected));
      await state.agent.send('do it');
      return lastToolResult();
    }

    test('execute is blocked by default', () async {
      final r = await run('systemctl restart nginx');
      expect(r['blocked'], isTrue);
      expect(r['error'], contains('Execute (x)'));
    });

    test('forbidden commands are blocked even when everything is allowed',
        () async {
      final r = await run('rm -rf /', configure: (ai) {
        for (final c in CommandClass.values) {
          ai.setMode(c, CommandMode.auto);
        }
      });
      expect(r['error'], contains('Always blocked'));
    });

    test('interactive programs are refused', () async {
      final r = await run('htop');
      expect(r['error'], contains('Interactive'));
    });

    test('sudo needs its own switch', () async {
      final r = await run('sudo ls /root');
      expect(r['error'], contains('sudo'));
    });

    test('commands can be switched off entirely', () async {
      final r =
          await run('ls', configure: (ai) => ai.setCommandsEnabled(false));
      expect(r['error'], contains('turned off'));
    });

    test('a disconnected server is reported', () async {
      final r = await run('ls', connected: false);
      expect(r['failed'], isTrue);
    });

    test('read commands run automatically', () async {
      final r = await run('ls');
      expect(r['failed'], isTrue);
      expect(r['error'], contains('Not connected'));
      final step = state.agent.entries
          .firstWhere((e) => e.kind == EntryKind.step && e.command == 'ls');
      expect(step.commandClass, CommandClass.read);
    });
  });

  test('write commands wait for approval and a rejection is reported',
      () async {
    setUpAgent([
      call('run_command', {'server': 'prod', 'command': 'mkdir backup'}),
      answer('ok'),
    ]);
    state.connections.add(server('prod'));

    final sending = state.agent.send('create backup folder');
    await pumpEventQueue();
    final step =
        state.agent.entries.firstWhere((e) => e.command == 'mkdir backup');
    expect(step.awaitingApproval, isTrue);
    expect(state.agent.awaitingApproval, isTrue);
    expect(step.commandClass, CommandClass.write);

    state.agent.decide(step, false);
    await sending;
    expect(lastToolResult()['rejected'], isTrue);
    expect(step.state, AgentStepState.blocked);
  });

  test('stop abandons the turn and keeps the history valid', () async {
    setUpAgent([
      call('run_command', {'server': 'prod', 'command': 'mkdir x'}),
      answer('late answer'),
    ]);
    state.connections.add(server('prod'));

    final sending = state.agent.send('make x');
    await pumpEventQueue();
    state.agent.stop();
    await sending;
    expect(state.agent.busy, isFalse);
    expect(state.agent.entries.last.text, 'Stopped.');

    model.replies
      ..clear()
      ..add(answer('fresh'));
    await state.agent.send('again');
    final roles = model.requests.last.map((m) => m['role']).toList();
    expect(roles, ['system', 'user']);
    expect(state.agent.entries.last.text, 'fresh');
  });

  test('model errors are shown as an error entry', () async {
    model = FakeModel([]);
    state = AppState(chatModel: (_) => _ThrowingModel());
    state.ai.setApiKey('k');
    await state.agent.send('hi');
    expect(state.agent.entries.last.kind, EntryKind.error);
    expect(state.agent.entries.last.text, 'Rate limit reached.');
    expect(state.agent.busy, isFalse);
  });

  test('the agent stops after too many steps', () async {
    setUpAgent([
      for (var i = 0; i < AiAgent.maxSteps; i++)
        call('list_servers', {}, id: 'c$i'),
    ]);
    await state.agent.send('loop');
    expect(state.agent.entries.last.text, contains('Stopped after'));
  });
}

class _ThrowingModel implements ChatModel {
  @override
  Future<List<String>> listModels() async => const [];

  @override
  Future<Map<String, dynamic>> complete(List<Map<String, dynamic>> messages,
          List<Map<String, dynamic>> tools) =>
      throw const AiException('Rate limit reached.', statusCode: 429);
}
