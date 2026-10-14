import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/main.dart';

void main() {
  testWidgets('connect form renders', (tester) async {
    await tester.pumpWidget(const App());
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Host'), findsOneWidget);
  });
}
