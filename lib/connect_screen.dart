import 'package:flutter/material.dart';

import 'ssh_connection.dart';
import 'theme.dart';
import 'ui.dart';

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
  var _showSecret = false;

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

  Widget _secretField(TextEditingController controller, String hint,
          {ValueChanged<String>? onSubmitted}) =>
      TextField(
        controller: controller,
        obscureText: !_showSecret,
        style: AppText.body,
        onSubmitted: onSubmitted,
        decoration: InputDecoration(
          hintText: hint,
          suffixIcon: IconButton(
            tooltip: _showSecret ? 'Hide' : 'Show',
            onPressed: () => setState(() => _showSecret = !_showSecret),
            icon: AppIcon('eye',
                size: 18,
                color: _showSecret
                    ? AppColors.textPrimary
                    : AppColors.textSecondary),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const TopBar(title: 'New host'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 34),
              children: [
                const Text('Server', style: AppText.section),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: LabeledField(
                        label: 'Host',
                        child: TextField(
                          controller: _host,
                          style: AppText.mono14,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 13),
                            hintText: 'example.com or 192.168.1.10',
                            hintStyle: AppText.mono14
                                .copyWith(color: AppColors.textSecondary),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 84,
                      child: LabeledField(
                        label: 'Port',
                        child: TextField(
                          controller: _port,
                          style: AppText.mono14,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Username',
                  child: TextField(
                    controller: _user,
                    style: AppText.body,
                    autocorrect: false,
                    decoration:
                        const InputDecoration(hintText: 'e.g. root or ubuntu'),
                  ),
                ),
                const SizedBox(height: 32),
                const Text('Authentication', style: AppText.section),
                const SizedBox(height: 16),
                Segmented<AuthMethod>(
                  options: const {
                    AuthMethod.key: 'SSH key',
                    AuthMethod.password: 'Password',
                  },
                  selected: _auth,
                  onChanged: (a) => setState(() => _auth = a),
                ),
                const SizedBox(height: 16),
                if (_auth == AuthMethod.password)
                  LabeledField(
                    label: 'Password',
                    child: _secretField(_pass, 'Account password',
                        onSubmitted: (_) => _connect()),
                  )
                else ...[
                  LabeledField(
                    label: 'Private key',
                    child: TextField(
                      controller: _key,
                      autocorrect: false,
                      minLines: 4,
                      maxLines: 8,
                      style: AppText.mono11.copyWith(
                          color: AppColors.textSecondary, height: 18 / 11),
                      decoration: InputDecoration(
                        hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
                        hintStyle: AppText.mono11.copyWith(height: 18 / 11),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  LabeledField(
                    label: 'Passphrase',
                    hint: 'Optional',
                    child: _secretField(
                        _passphrase, 'Passphrase for encrypted key'),
                  ),
                ],
                const SizedBox(height: 32),
                PrimaryButton(label: 'Connect', onPressed: _connect),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
