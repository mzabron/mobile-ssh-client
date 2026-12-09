import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/main.dart';

void main() {
  testWidgets('add server form switches between password and key',
      (tester) async {
    await tester.pumpWidget(const App());
    expect(find.text('Servers'), findsWidgets);
    expect(find.text('No servers yet'), findsOneWidget);

    await tester.tap(find.byTooltip('New server'));
    await tester.pumpAndSettle();
    expect(find.text('New host'), findsOneWidget);
    expect(find.text('Host'), findsOneWidget);
    expect(find.text('Password'), findsNWidgets(3));
    expect(find.text('Private key'), findsNothing);

    final password = find.byType(TextField).last;
    expect(tester.widget<TextField>(password).obscureText, isTrue);
    await tester.tap(find.byTooltip('Show'));
    await tester.pump();
    expect(tester.widget<TextField>(password).obscureText, isFalse);

    await tester.tap(find.text('SSH key'));
    await tester.pumpAndSettle();
    expect(find.text('Private key'), findsOneWidget);
    expect(find.text('Passphrase'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Key passphrase'), findsOneWidget);
  });

  testWidgets('logs tab is reachable from home', (tester) async {
    await tester.pumpWidget(const App());
    await tester.tap(find.text('Logs'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No alerts yet'), findsOneWidget);
    expect(find.byTooltip('Clear logs'), findsOneWidget);
    expect(find.byTooltip('New server'), findsNothing);
  });
}
