import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/main.dart';

void main() {
  testWidgets('add server form switches between password and key',
      (tester) async {
    await tester.pumpWidget(const App());
    expect(find.text('Servers'), findsWidgets);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Host'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    expect(find.text('Private key'), findsNothing);

    await tester.tap(find.text('Key'));
    await tester.pumpAndSettle();
    expect(find.text('Private key'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Password'), findsNothing);
  });

  testWidgets('logs tab is reachable from home', (tester) async {
    await tester.pumpWidget(const App());
    await tester.tap(find.byIcon(Icons.notifications));
    await tester.pumpAndSettle();
    expect(find.textContaining('No alerts yet'), findsOneWidget);
    expect(find.byTooltip('Clear logs'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });
}
