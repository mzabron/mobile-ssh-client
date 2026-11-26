import 'package:flutter/material.dart';

import 'ai/agent_sheet.dart';
import 'ai/ai_settings.dart';
import 'ai/chat_clients.dart';
import 'ai/command_policy.dart';
import 'app_state.dart';
import 'theme.dart';
import 'ui.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _key = TextEditingController();
  final _url = TextEditingController();
  final _model = TextEditingController();
  bool _showKey = false;
  bool _loadingModels = false;
  List<String>? _models;
  String? _status;
  bool _statusIsError = false;
  AiSettings? _ai;

  static const _examples = {
    CommandClass.read: 'ls, cat, df, ps, top -b, grep, find',
    CommandClass.write: 'mkdir, touch, cp, mv, rm, > file, sed -i',
    CommandClass.execute:
        'systemctl restart, apt, kill, scripts, unknown programs',
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ai = AppScope.of(context).ai;
    if (ai != _ai) {
      _ai = ai;
      _syncFields();
    }
  }

  @override
  void dispose() {
    _key.dispose();
    _url.dispose();
    _model.dispose();
    super.dispose();
  }

  void _syncFields() {
    final ai = _ai!;
    _key.text = ai.apiKey;
    _url.text = ai.provider.customUrl ? ai.baseUrl : '';
    _model.text = ai.model;
  }

  Future<void> _changeProvider(AiProvider provider) async {
    await _ai!.setProvider(provider);
    if (!mounted) return;
    setState(() {
      _models = null;
      _status = null;
      _showKey = false;
      _syncFields();
    });
  }

  Future<void> _save() async {
    final ai = _ai!;
    FocusScope.of(context).unfocus();
    if (ai.provider.customUrl) await ai.setBaseUrl(_url.text);
    await ai.setApiKey(_key.text);
    await ai.setModel(_model.text);
    if (!mounted) return;
    if (ai.baseUrl.isEmpty) {
      setState(() {
        _status = 'Enter the server address.';
        _statusIsError = true;
      });
      return;
    }
    if (ai.provider.keyRequired && !ai.hasApiKey) {
      setState(() {
        _models = null;
        _status = 'Saved. Add an API key to use this provider.';
        _statusIsError = false;
      });
      return;
    }
    await _loadModels();
  }

  Future<void> _loadModels() async {
    final ai = _ai!;
    setState(() {
      _loadingModels = true;
      _status = null;
    });
    try {
      final models = chatModelsOnly(await createChatModel(ai).listModels());
      if (!mounted) return;
      if (ai.model.isEmpty ||
          (models.isNotEmpty && !models.contains(ai.model))) {
        final pick = pickDefaultModel(ai.provider, models);
        if (pick.isNotEmpty) {
          await ai.setModel(pick);
          _model.text = pick;
        }
      }
      setState(() {
        _models = models;
        _status = ai.model.isEmpty
            ? 'Connected · choose a model from the list'
            : 'Connected · ${models.length} models available';
        _statusIsError = false;
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.message;
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _loadingModels = false);
    }
  }

  Future<void> _pickModel() async {
    if (_models == null) await _loadModels();
    final models = _models;
    if (!mounted || models == null || models.isEmpty) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final m in models)
              ListTile(
                title: Text(m, style: AppText.mono13),
                trailing: m == _ai!.model
                    ? const Icon(Icons.check,
                        size: 18, color: AppColors.textPrimary)
                    : null,
                onTap: () => Navigator.of(context).pop(m),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    await _ai!.setModel(picked);
    _model.text = picked;
  }

  @override
  Widget build(BuildContext context) {
    final ai = AppScope.of(context).ai;
    return ListenableBuilder(
      listenable: ai,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(title: 'Settings', trailing: AgentButton()),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 34),
              children: [
                _header('AI agent'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _agentSection(ai),
                ),
                _header('AI restrictions'),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text(
                    'Decide what the agent may do on your servers. The app '
                    'checks every command itself – the AI can\'t change these rules.',
                    style: AppText.caption,
                  ),
                ),
                DecoratedBox(
                  decoration: topBorder,
                  child: Column(
                    children: [
                      SettingRow(
                        title: 'Let the agent run commands',
                        caption:
                            'When off, it can only read metrics and alerts',
                        value: ai.commandsEnabled,
                        onChanged: ai.setCommandsEnabled,
                      ),
                      for (final c in CommandClass.values) _modeRow(ai, c),
                      SettingRow(
                        title: 'Allow sudo',
                        caption:
                            'Only works for sudo without a password prompt',
                        value: ai.allowSudo,
                        onChanged: ai.setAllowSudo,
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Text(
                    'Always blocked: deleting system or home directories, '
                    'formatting disks, writing to raw devices, shutdown and '
                    'reboot. Interactive programs (vim, htop, less…) can\'t run '
                    'either. Anything the app doesn\'t recognize counts as '
                    'execute (x).',
                    style: AppText.caption,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        child: Text(text, style: AppText.section),
      );

  Widget _agentSection(AiSettings ai) {
    final provider = ai.provider;
    const mono = AppText.mono14;
    final monoHint = mono.copyWith(color: AppColors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledField(
          label: 'Provider',
          child: AppDropdown<AiProvider>(
            value: provider,
            items: {for (final p in AiProvider.values) p: p.label},
            onChanged: _changeProvider,
          ),
        ),
        if (provider.customUrl) ...[
          const SizedBox(height: 16),
          LabeledField(
            label: 'Server address',
            child: TextField(
              controller: _url,
              autocorrect: false,
              keyboardType: TextInputType.url,
              style: mono,
              decoration: InputDecoration(
                hintText: provider == AiProvider.ollama
                      ? 'http://192.168.1.10:11434 or /api/chat'
                    : 'https://example.com/v1',
                hintStyle: monoHint,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        LabeledField(
          label:
              provider.customUrl ? 'Authorization (Bearer token)' : 'API key',
          hint: !provider.keyRequired
              ? 'Optional'
              : (ai.hasApiKey ? 'Saved' : 'Not set'),
          child: TextField(
            controller: _key,
            obscureText: !_showKey,
            autocorrect: false,
            enableSuggestions: false,
            style: mono,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              hintText: provider.customUrl
                  ? 'Token or Bearer <token>'
                  : 'Paste your API key',
              hintStyle: monoHint,
              suffixIcon: IconButton(
                tooltip: _showKey ? 'Hide' : 'Show',
                onPressed: () => setState(() => _showKey = !_showKey),
                icon: AppIcon('eye',
                    size: 18,
                    color: _showKey
                        ? AppColors.textPrimary
                        : AppColors.textSecondary),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: 'Model',
          child: TextField(
            controller: _model,
            autocorrect: false,
            style: mono,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              hintText: 'Model name',
              hintStyle: monoHint,
              suffixIcon: IconButton(
                tooltip: 'Choose from list',
                onPressed: _loadingModels ? null : _pickModel,
                icon: const Icon(Icons.list,
                    size: 20, color: AppColors.textSecondary),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          provider.customUrl
              ? 'Bearer tokens are kept in secure storage and sent as an '
                  'Authorization: Bearer header.'
              : 'API keys are kept in the device\'s secure storage. Each '
                  'provider remembers its own key and model.',
          style: AppText.caption,
        ),
        const SizedBox(height: 12),
        PrimaryButton(label: 'Save', onPressed: _save),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _status == null
                  ? const Text('Load the models to test the connection.',
                      style: AppText.caption)
                  : Text(
                      _status!,
                      style: AppText.caption.copyWith(
                        color: _statusIsError ? AppColors.crit : AppColors.ok,
                      ),
                    ),
            ),
            TextButton(
              onPressed: _loadingModels ? null : _loadModels,
              child: Text(_loadingModels ? 'Loading…' : 'Load models'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _modeRow(AiSettings ai, CommandClass c) {
    final enabled = ai.commandsEnabled;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Pill(c.letter, color: commandClassColor(c)),
                      const SizedBox(width: 8),
                      Text(
                        c.label[0].toUpperCase() + c.label.substring(1),
                        style: AppText.body,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(_examples[c]!, style: AppText.caption),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 150,
              child: IgnorePointer(
                ignoring: !enabled,
                child: AppDropdown<CommandMode>(
                  value: ai.mode(c),
                  items: {for (final m in CommandMode.values) m: m.label},
                  onChanged: (m) => ai.setMode(c, m),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
