import 'package:flutter/material.dart';

import 'ai/agent.dart';
import 'ai/ai_settings.dart';
import 'ai/chat_clients.dart';
import 'alert_monitor.dart';
import 'alerts.dart';
import 'ssh_connection.dart';

enum HomePage { servers, logs, settings }

class AppState extends ChangeNotifier {
  AppState({AiSettings? aiSettings, ChatModel Function(AiSettings)? chatModel})
      : ai = aiSettings ?? AiSettings() {
    log.addListener(_markReadIfVisible);
    homePage.addListener(_markReadIfVisible);
    agent = AiAgent(state: this, chatModel: chatModel ?? createChatModel);
    _provider = ai.provider;
    ai.addListener(_onAiSettings);
  }

  final AiSettings ai;
  late AiProvider _provider;

  void _onAiSettings() {
    if (ai.provider != _provider) {
      _provider = ai.provider;
      agent.clear();
    }
  }

  final connections = <SshConnection>[];
  final log = AlertLog();
  final homePage = ValueNotifier(HomePage.servers);
  final navigatorKey = GlobalKey<NavigatorState>();
  late final AiAgent agent;
  final _monitors = <SshConnection, AlertMonitor>{};

  void addConnection(SshConnection conn) {
    _monitors[conn] = AlertMonitor.forConnection(conn, log);
    connections.add(conn);
    notifyListeners();
    conn.connect();
  }

  void removeConnection(SshConnection conn) {
    conn.disconnect();
    _monitors.remove(conn)?.dispose();
    connections.remove(conn);
    notifyListeners();
  }

  void _markReadIfVisible() {
    if (homePage.value == HomePage.logs) log.markAllRead();
  }

  @override
  void dispose() {
    for (final m in _monitors.values) {
      m.dispose();
    }
    for (final c in connections) {
      c.disconnect();
    }
    ai.removeListener(_onAiSettings);
    agent.dispose();
    log.dispose();
    homePage.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!.notifier!;
  }

  static AppState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier;

  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!.notifier!;
  }
}
