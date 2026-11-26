import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/ai/ai_settings.dart';
import 'package:mobile_ssh_client/ai/command_policy.dart';
import 'package:mobile_ssh_client/ai/chat_clients.dart';
import 'package:mobile_ssh_client/app_state.dart';
import 'package:mobile_ssh_client/main.dart';
import 'package:mobile_ssh_client/ssh_connection.dart';

class ScriptedModel implements ChatModel {
  @override
  Future<List<String>> listModels() async => const [];

  ScriptedModel(this.replies);

  final List<Map<String, dynamic>> replies;

  @override
  Future<Map<String, dynamic>> complete(List<Map<String, dynamic>> messages,
          List<Map<String, dynamic>> tools) async =>
      replies.isEmpty
          ? {'role': 'assistant', 'content': 'done'}
          : replies.removeAt(0);
}

void main() {
  testWidgets('without a key the agent points to Settings', (tester) async {
    await tester.pumpWidget(const App());
    await tester.tap(find.byTooltip('AI agent').first);
    await tester.pumpAndSettle();
    expect(find.text('Connect the agent'), findsOneWidget);

    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(find.text('Provider'), findsOneWidget);
    expect(find.text('API key'), findsOneWidget);
    expect(find.text('AI restrictions'), findsOneWidget);
  });

  testWidgets('local providers expose the bearer token field', (tester) async {
    final state = AppState();
    await state.ai.setProvider(AiProvider.ollama);
    await tester.pumpWidget(App(state: state));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Authorization (Bearer token)'), findsOneWidget);
    expect(find.text('Token or Bearer <token>'), findsOneWidget);
  });

  testWidgets('a write command shows an approval card that can be rejected',
      (tester) async {
    final state = AppState(
      chatModel: (_) => ScriptedModel([
        {
          'role': 'assistant',
          'tool_calls': [
            {
              'id': '1',
              'type': 'function',
              'function': {
                'name': 'run_command',
                'arguments': jsonEncode({
                  'server': 'prod',
                  'command': 'mkdir backup',
                  'reason': 'Creates the folder you asked for.',
                }),
              },
            },
          ],
        },
        {'role': 'assistant', 'content': 'You rejected the command.'},
      ]),
    );
    await state.ai.setApiKey('k');
    final conn = SshConnection(host: 'prod', port: 22, username: 'root');
    conn.status.value = SshStatus.connected;
    state.connections.add(conn);

    await tester.pumpWidget(App(state: state));
    await tester.tap(find.byTooltip('AI agent').first);
    await tester.pumpAndSettle();
    expect(find.text('Try'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'create backup folder');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    expect(find.text('Agent wants to run on root@prod'), findsOneWidget);
    expect(find.text('mkdir backup'), findsOneWidget);
    expect(find.text('w · write'), findsOneWidget);
    expect(find.text('Creates the folder you asked for.'), findsOneWidget);
    expect(find.text('create backup folder'), findsOneWidget);

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    expect(find.text('Run'), findsNothing);
    expect(find.text('You rejected the command.'), findsOneWidget);
  });

  testWidgets('restrictions can be changed in Settings', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState();
    await tester.pumpWidget(App(state: state));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(state.ai.mode(CommandClass.write), CommandMode.ask);
    await tester.tap(find.text('Ask first'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatically').last);
    await tester.pumpAndSettle();
    expect(state.ai.mode(CommandClass.write), CommandMode.auto);

    await tester.tap(find.text('Let the agent run commands'));
    await tester.pump();
    expect(state.ai.commandsEnabled, isFalse);
  });
}
