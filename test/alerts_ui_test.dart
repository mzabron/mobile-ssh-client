import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/alerts.dart';
import 'package:mobile_ssh_client/logs_page.dart';
import 'package:mobile_ssh_client/servers_page.dart';
import 'package:mobile_ssh_client/ssh_connection.dart';
import 'package:mobile_ssh_client/theme.dart';

void main() {
  Future<void> pumpServers(
    WidgetTester tester,
    SshConnection conn, {
    void Function(SshConnection)? onRemove,
  }) =>
      tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ServersPage(
            connections: [conn],
            onAdd: () {},
            onRemove: onRemove ?? (_) {},
          ),
        ),
      ));

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Server actions'));
    await tester.pumpAndSettle();
  }

  Future<SshConnection> openSettings(WidgetTester tester) async {
    final conn = SshConnection(host: 'prod', port: 22, username: 'root');
    await pumpServers(tester, conn);
    await openMenu(tester);
    expect(find.text('Disconnect'), findsOneWidget);
    await tester.tap(find.text('Alert settings'));
    await tester.pumpAndSettle();
    expect(find.text('Alerts'), findsOneWidget);
    return conn;
  }

  TextButton saveButton(WidgetTester tester) =>
      tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save'));

  final cpuSwitch = find.text('High CPU usage');
  final settingsTitle = find.text('Alerts');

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
    expect(settingsTitle, findsNothing);
    expect(find.text('Alert settings saved'), findsOneWidget);
  });

  testWidgets('leaving with unsaved changes asks to discard', (tester) async {
    final conn = await openSettings(tester);
    await tester.tap(find.byTooltip('Reset to defaults'));
    await tester.tap(cpuSwitch);
    await tester.pump();

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(settingsTitle, findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(settingsTitle, findsNothing);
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
    await pumpServers(tester, conn, onRemove: removed.add);
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text('root@prod:22'), findsOneWidget);

    await openMenu(tester);
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();
    expect(conn.status.value, SshStatus.closed);
    expect(find.text('Disconnected'), findsOneWidget);

    await openMenu(tester);
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Disconnect'), findsNothing);
    await tester.tap(find.text('Remove server'));
    await tester.pumpAndSettle();
    expect(find.text('Remove root@prod?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(removed, isEmpty);

    await openMenu(tester);
    await tester.tap(find.text('Remove server'));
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

  testWidgets('logs page groups by day, lists newest first and filters',
      (tester) async {
    final log = AlertLog();
    final now = DateTime.now();
    AlertEvent event(String title, AlertSeverity s, DateTime time) =>
        AlertEvent(
          time: time,
          server: 'root@prod',
          kind: AlertKind.highCpu,
          severity: s,
          title: title,
        );
    log
      ..add(event('High memory usage · 88%', AlertSeverity.warning,
          now.subtract(const Duration(days: 1))))
      ..add(event('Connected', AlertSeverity.info,
          now.subtract(const Duration(minutes: 5))))
      ..add(event('Disk almost full · 91%', AlertSeverity.warning,
          now.subtract(const Duration(minutes: 2))))
      ..add(event('Connection lost', AlertSeverity.critical, now));

    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(), home: Scaffold(body: LogsPage(log: log))));

    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('Today'), lessThan(y('Connection lost')));
    expect(y('Connection lost'), lessThan(y('Disk almost full · 91%')));
    expect(y('Disk almost full · 91%'), lessThan(y('Connected')));
    expect(y('Connected'), lessThan(y('Yesterday')));
    expect(y('Yesterday'), lessThan(y('High memory usage · 88%')));
    expect(find.text('3 events'), findsOneWidget);
    expect(find.text('1 event'), findsOneWidget);
    expect(find.text('2m'), findsOneWidget);
    expect(find.text('now'), findsOneWidget);

    await tester.tap(find.text('Warning'));
    await tester.pump();
    expect(find.text('Disk almost full · 91%'), findsOneWidget);
    expect(find.text('High memory usage · 88%'), findsOneWidget);
    expect(find.text('Connection lost'), findsNothing);
    expect(find.text('Connected'), findsNothing);
  });
}
