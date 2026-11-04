import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/ssh_connection.dart';

Future<int> closedPort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

void main() {
  test('a failed connection can be retried', () async {
    final conn = SshConnection(
        host: '127.0.0.1', port: await closedPort(), username: 'u');
    await conn.connect();
    expect(conn.status.value, SshStatus.error);
    expect(conn.lastError, isNotNull);
    expect(conn.isActive, isFalse);

    final retry = conn.connect();
    expect(conn.status.value, SshStatus.connecting);
    expect(conn.lastError, isNull);
    await retry;
    expect(conn.status.value, SshStatus.error);
  });

  test('disconnect while connecting wins over the late failure', () async {
    final conn = SshConnection(
        host: '127.0.0.1', port: await closedPort(), username: 'u');
    final attempt = conn.connect();
    conn.disconnect();
    expect(conn.status.value, SshStatus.closed);
    expect(conn.closedByUser, isTrue);

    await attempt;
    expect(conn.status.value, SshStatus.closed);
    expect(conn.lastError, isNull);
  });

  test('connect while already connecting is ignored', () async {
    final conn = SshConnection(
        host: '127.0.0.1', port: await closedPort(), username: 'u');
    final first = conn.connect();
    final second = conn.connect();
    await Future.wait([first, second]);
    final text = conn.terminal.buffer.getText();
    expect('Connecting to'.allMatches(text), hasLength(1));
  });
}
