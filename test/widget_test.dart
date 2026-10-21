import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/main.dart';

void main() {
  testWidgets('empty home opens connect form', (tester) async {
    await tester.pumpWidget(const App());
    expect(find.text('New connection'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();
    expect(find.text('Host'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
  });
}
