import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/server_screen.dart';
import 'package:mobile_ssh_client/ssh_connection.dart';

void main() {
  testWidgets(
      'Windows terminal takes hardware keys without a text input client',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final conn = SshConnection(host: 'h', port: 22, username: 'u');
    final out = <String>[];
    conn.terminal.onOutput = out.add;

    await tester.pumpWidget(MaterialApp(home: ServerScreen(connection: conn)));
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyL, character: 'l');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS, character: 's');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: 'ą');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

    expect(out.join(), 'lsą\r\x7f\x03');

    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Android terminal still uses the text input client',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final conn = SshConnection(host: 'h', port: 22, username: 'u');

    await tester.pumpWidget(MaterialApp(home: ServerScreen(connection: conn)));
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isTrue);

    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
}
