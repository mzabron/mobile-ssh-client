import 'package:flutter/material.dart';

import 'ssh_connection.dart';

enum AuthMethod { password, key }

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '22');
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _key = TextEditingController();
  final _passphrase = TextEditingController();
  var _auth = AuthMethod.password;

  @override
  void dispose() {
    for (final c in [_host, _port, _user, _pass, _key, _passphrase]) {
      c.dispose();
    }
    super.dispose();
  }

  void _connect() {
    final host = _host.text.trim();
    final user = _user.text.trim();
    if (host.isEmpty || user.isEmpty) return;
    final useKey = _auth == AuthMethod.key;
    if (useKey && _key.text.trim().isEmpty) return;
    Navigator.of(context).pop(SshConnection(
      host: host,
      port: int.tryParse(_port.text.trim()) ?? 22,
      username: user,
      password: useKey ? null : _pass.text,
      privateKey: useKey ? _key.text.trim() : null,
      passphrase:
          useKey && _passphrase.text.isNotEmpty ? _passphrase.text : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New server')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _host,
            decoration: const InputDecoration(labelText: 'Host'),
            keyboardType: TextInputType.url,
            autocorrect: false,
          ),
          TextField(
            controller: _port,
            decoration: const InputDecoration(labelText: 'Port'),
            keyboardType: TextInputType.number,
          ),
          TextField(
            controller: _user,
            decoration: const InputDecoration(labelText: 'Username'),
            autocorrect: false,
          ),
          const SizedBox(height: 16),
          SegmentedButton<AuthMethod>(
            segments: const [
              ButtonSegment(value: AuthMethod.password, label: Text('Password')),
              ButtonSegment(value: AuthMethod.key, label: Text('Key')),
            ],
            selected: {_auth},
            onSelectionChanged: (s) => setState(() => _auth = s.first),
          ),
          if (_auth == AuthMethod.password)
            TextField(
              controller: _pass,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
              onSubmitted: (_) => _connect(),
            )
          else ...[
            TextField(
              controller: _key,
              decoration: const InputDecoration(
                labelText: 'Private key',
                hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
              ),
              autocorrect: false,
              minLines: 3,
              maxLines: 8,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
            TextField(
              controller: _passphrase,
              decoration:
                  const InputDecoration(labelText: 'Passphrase (optional)'),
              obscureText: true,
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(onPressed: _connect, child: const Text('Connect')),
        ],
      ),
    );
  }
}
