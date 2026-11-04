import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/alerts.dart';
import 'package:mobile_ssh_client/logs_page.dart';
import 'package:mobile_ssh_client/servers_page.dart';
import 'package:mobile_ssh_client/ssh_connection.dart';

void main() {
  Future<SshConnection> openSettings(WidgetTester tester) async {
    final conn = SshConnection(host: 'prod', port: 22, username: 'root');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ServersPage(
          connections: [conn],
          onAdd: () {},
          onRemove: (_) {},
        ),
      ),
    ));
    expect(find.byTooltip('Disconnect'), findsOneWidget);
    await tester.tap(find.byTooltip('Alert settings'));
    await tester.pumpAndSettle();
    expect(find.text('Alerts · root@prod'), findsOneWidget);
    return conn;
  }

  TextButton saveButton(WidgetTester tester) =>
      tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save'));

  final cpuSwitch = find.widgetWithText(SwitchListTile, 'High CPU usage');

  testWidgets('changes apply only after Save', (tester) async {
    final conn = await openSettings(tester);
    expect(find.widgetWithText(TextField, '90'), findsWidgets);
    expect(saveButton(tester).onPressed, isNull);

    await tester.tap(cpuSwitch);
    await tester.pump();
    expect(conn.alertSettings[AlertKind.highCpu].enabled, isTrue);
    expect(saveButton(tester).onPressed, isNotNull);

    await tester.tap(cpuSwitch);
    await tester.pump();
    expect(saveButton(tester).onPressed, isNull);

    await tester.tap(cpuSwitch);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(conn.alertSettings[AlertKind.highCpu].enabled, isFalse);
    expect(find.text('Alerts · root@prod'), findsNothing);
    expect(find.text('Alert settings saved'), findsOneWidget);
  });

  testWidgets('leaving with unsaved changes asks to discard', (tester) async {
    final conn = await openSettings(tester);
    await tester.tap(find.byTooltip('Reset to defaults'));
    await tester.tap(cpuSwitch);
    await tester.pump();

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Alerts · root@prod'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Alerts · root@prod'), findsNothing);
    expect(conn.alertSettings[AlertKind.highCpu].enabled, isTrue);
  });

  testWidgets('threshold can be typed, out-of-range input is clamped',
      (tester) async {
    final conn = await openSettings(tester);
    final cpuField = find.byType(TextField).first;
    Slider cpuSlider() => tester.widget<Slider>(find.byType(Slider).first);

    await tester.enterText(cpuField, '87');
    await tester.pump();
    expect(cpuSlider().value, 87);
    expect(saveButton(tester).onPressed, isNotNull);
    expect(conn.alertSettings[AlertKind.highCpu].threshold, 90);

    await tester.enterText(cpuField, '150');
    await tester.pump();
    expect(find.text('0–100'), findsOneWidget);
    expect(cpuSlider().value, 87);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(cpuSlider().value, 100);
    expect(find.text('0–100'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(conn.alertSettings[AlertKind.highCpu].threshold, 100);
  });

  testWidgets('disconnect keeps the server, remove asks first', (tester) async {
    final conn = SshConnection(host: 'prod', port: 22, username: 'root');
    final removed = <SshConnection>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ServersPage(
          connections: [conn],
          onAdd: () {},
          onRemove: removed.add,
        ),
      ),
    ));

    await tester.tap(find.byTooltip('Disconnect'));
    await tester.pump();
    expect(conn.status.value, SshStatus.closed);
    expect(find.byTooltip('Connect'), findsOneWidget);
    expect(find.byTooltip('Disconnect'), findsNothing);
    expect(find.textContaining('disconnected'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove server'));
    await tester.pumpAndSettle();
    expect(find.text('Remove root@prod?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(removed, isEmpty);

    await tester.tap(find.byTooltip('Remove server'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(removed, [conn]);
  });

  testWidgets('percentage thresholds go down to 0%', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openSettings(tester);
    final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
    expect(sliders, hasLength(3));
    for (final s in sliders) {
      expect(s.min, 0);
      expect(s.max, 100);
    }
  });

  testWidgets('logs page lists newest first and filters by severity',
      (tester) async {
    final log = AlertLog();
    AlertEvent event(String title, AlertSeverity s, int minute) => AlertEvent(
          time: DateTime.now().copyWith(minute: minute),
          server: 'root@prod',
          kind: AlertKind.highCpu,
          severity: s,
          title: title,
        );
    log
      ..add(event('Connected to root@prod', AlertSeverity.info, 1))
      ..add(event('Disk almost full on root@prod', AlertSeverity.warning, 2))
      ..add(event('Connection to root@prod lost', AlertSeverity.critical, 3));

    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: LogsPage(log: log))));

    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((t) => (t.title as Text).data)
        .toList();
    expect(titles, [
      'Connection to root@prod lost',
      'Disk almost full on root@prod',
      'Connected to root@prod',
    ]);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Warning'));
    await tester.pump();
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('Disk almost full on root@prod'), findsOneWidget);
  });
}
