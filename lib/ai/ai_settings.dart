import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'command_policy.dart';

enum CommandMode { auto, ask, blocked }

extension CommandModeLabel on CommandMode {
  String get label => switch (this) {
        CommandMode.auto => 'Automatically',
        CommandMode.ask => 'Ask first',
        CommandMode.blocked => 'Blocked',
      };
}

enum ApiProtocol { openAiCompatible, anthropic }

class BuiltinAi {
  const BuiltinAi({required this.url, required this.token});

  static const fromEnvironment = BuiltinAi(
    url: String.fromEnvironment('BUILTIN_AI_URL'),
    token: String.fromEnvironment('BUILTIN_AI_TOKEN'),
  );

  static const none = BuiltinAi(url: '', token: '');

  final String url;
  final String token;

  bool get available => url.isNotEmpty && token.isNotEmpty;
}

enum AiProvider {
  builtin(
    label: 'Built-in (Gemini)',
    baseUrl: '',
    defaultModel: 'gemini-flash-lite-latest',
    keyRequired: false,
  ),
  gemini(
    label: 'Google Gemini',
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai/',
    defaultModel: 'gemini-flash-latest',
  ),
  openai(label: 'OpenAI', baseUrl: 'https://api.openai.com/v1/'),
  anthropic(
    label: 'Anthropic (Claude)',
    baseUrl: 'https://api.anthropic.com/v1/',
    defaultModel: 'claude-opus-5-5',
    protocol: ApiProtocol.anthropic,
  ),
  groq(label: 'Groq', baseUrl: 'https://api.groq.com/openai/v1/'),
  openrouter(label: 'OpenRouter', baseUrl: 'https://openrouter.ai/api/v1/'),
  ollama(
    label: 'Ollama (local)',
    baseUrl: '',
    keyRequired: false,
    customUrl: true,
  ),
  custom(
    label: 'Custom (OpenAI-compatible)',
    baseUrl: '',
    keyRequired: false,
    customUrl: true,
  );

  const AiProvider({
    required this.label,
    required this.baseUrl,
    this.defaultModel = '',
    this.protocol = ApiProtocol.openAiCompatible,
    this.keyRequired = true,
    this.customUrl = false,
  });

  final String label;
  final String baseUrl;
  final String defaultModel;
  final ApiProtocol protocol;
  final bool keyRequired;
  final bool customUrl;
}

class AiSettings extends ChangeNotifier {
  AiSettings({this.persist = false, this.builtin = BuiltinAi.fromEnvironment})
      : _provider = builtin.available ? AiProvider.builtin : AiProvider.gemini;

  static const _keyProvider = 'ai.provider';
  static const _keyEnabled = 'ai.commandsEnabled';
  static const _keySudo = 'ai.allowSudo';
  static const _legacyApiKey = 'ai.apiKey';
  static const _legacyModel = 'ai.model';
  static String _apiKeyKey(AiProvider p) => 'ai.apiKey.${p.name}';
  static String _modelKey(AiProvider p) => 'ai.model.${p.name}';
  static String _urlKey(AiProvider p) => 'ai.baseUrl.${p.name}';
  static String _modeKey(CommandClass c) => 'ai.mode.${c.name}';

  final bool persist;
  final BuiltinAi builtin;

  AiProvider _provider;
  final _apiKeys = <AiProvider, String>{};
  final _models = <AiProvider, String>{};
  final _urls = <AiProvider, String>{};
  bool _commandsEnabled = true;
  bool _allowSudo = false;
  final _modes = {
    CommandClass.read: CommandMode.auto,
    CommandClass.write: CommandMode.ask,
    CommandClass.execute: CommandMode.blocked,
  };

  AiProvider get provider => _provider;

  AiProvider get defaultProvider =>
      builtin.available ? AiProvider.builtin : AiProvider.gemini;

  List<AiProvider> get providers => [
        for (final p in AiProvider.values)
          if (p != AiProvider.builtin || builtin.available) p,
      ];

  bool get isBuiltin => _provider == AiProvider.builtin;

  String get apiKey => isBuiltin ? builtin.token : (_apiKeys[_provider] ?? '');
  bool get hasApiKey => apiKey.isNotEmpty;
  String get model => _models[_provider] ?? _provider.defaultModel;
  String get baseUrl {
    if (isBuiltin) return builtin.url;
    final url = _provider.customUrl ? _urls[_provider] : null;
    return url == null || url.isEmpty ? _provider.baseUrl : url;
  }

  bool get isConfigured =>
      (hasApiKey || !_provider.keyRequired) &&
      model.isNotEmpty &&
      baseUrl.isNotEmpty;

  bool get commandsEnabled => _commandsEnabled;
  bool get allowSudo => _allowSudo;
  CommandMode mode(CommandClass c) => _modes[c]!;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedProvider = prefs.getString(_keyProvider);
      _provider = providers.firstWhere(
        (p) => p.name == storedProvider,
        orElse: () => defaultProvider,
      );
      for (final p in AiProvider.values) {
        final model = prefs.getString(_modelKey(p));
        if (model != null) _models[p] = model;
        final url = prefs.getString(_urlKey(p));
        if (url != null) _urls[p] = url;
      }
      final legacyModel = prefs.getString(_legacyModel);
      if (legacyModel != null && !_models.containsKey(AiProvider.gemini)) {
        _models[AiProvider.gemini] = legacyModel;
      }
      _commandsEnabled = prefs.getBool(_keyEnabled) ?? true;
      _allowSudo = prefs.getBool(_keySudo) ?? false;
      for (final c in CommandClass.values) {
        final stored = prefs.getString(_modeKey(c));
        final mode = CommandMode.values.where((m) => m.name == stored);
        if (mode.isNotEmpty) _modes[c] = mode.first;
      }
    } catch (e) {
      debugPrint('AI settings: could not read preferences: $e');
    }
    try {
      const storage = FlutterSecureStorage();
      for (final p in AiProvider.values) {
        final key = await storage.read(key: _apiKeyKey(p));
        if (key != null && key.isNotEmpty) _apiKeys[p] = key;
      }
      final legacyKey = await storage.read(key: _legacyApiKey);
      if (legacyKey != null &&
          legacyKey.isNotEmpty &&
          !_apiKeys.containsKey(AiProvider.gemini)) {
        _apiKeys[AiProvider.gemini] = legacyKey;
      }
    } catch (e) {
      debugPrint('AI settings: could not read API keys: $e');
    }
    notifyListeners();
  }

  Future<void> setProvider(AiProvider provider) async {
    if (provider == _provider || !providers.contains(provider)) return;
    _provider = provider;
    notifyListeners();
    await _save((p) => p.setString(_keyProvider, provider.name));
  }

  Future<void> setApiKey(String key) async {
    final value = key.trim();
    final provider = _provider;
    if (provider == AiProvider.builtin) return;
    if (value.isEmpty) {
      _apiKeys.remove(provider);
    } else {
      _apiKeys[provider] = value;
    }
    notifyListeners();
    if (!persist) return;
    try {
      const storage = FlutterSecureStorage();
      if (value.isEmpty) {
        await storage.delete(key: _apiKeyKey(provider));
      } else {
        await storage.write(key: _apiKeyKey(provider), value: value);
      }
    } catch (e) {
      debugPrint('AI settings: could not save the API key: $e');
    }
  }

  Future<void> setModel(String model) async {
    final value = model.trim();
    final provider = _provider;
    _models[provider] = value;
    notifyListeners();
    await _save((p) => p.setString(_modelKey(provider), value));
  }

  Future<void> setBaseUrl(String url) async {
    var value = url.trim();
    if (value.isNotEmpty && !value.endsWith('/')) value = '$value/';
    final provider = _provider;
    _urls[provider] = value;
    notifyListeners();
    await _save((p) => p.setString(_urlKey(provider), value));
  }

  Future<void> setCommandsEnabled(bool value) async {
    _commandsEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_keyEnabled, value));
  }

  Future<void> setAllowSudo(bool value) async {
    _allowSudo = value;
    notifyListeners();
    await _save((p) => p.setBool(_keySudo, value));
  }

  Future<void> setMode(CommandClass c, CommandMode mode) async {
    _modes[c] = mode;
    notifyListeners();
    await _save((p) => p.setString(_modeKey(c), mode.name));
  }

  Future<void> _save(Future<bool> Function(SharedPreferences) write) async {
    if (!persist) return;
    try {
      await write(await SharedPreferences.getInstance());
    } catch (e) {
      debugPrint('AI settings: could not save preferences: $e');
    }
  }
}
