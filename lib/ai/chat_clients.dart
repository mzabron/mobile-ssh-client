import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_settings.dart';

abstract class ChatModel {
  Future<Map<String, dynamic>> complete(
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools,
  );

  Future<List<String>> listModels();
}

class AiException implements Exception {
  const AiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

ChatModel createChatModel(AiSettings s, {http.Client? httpClient}) =>
    switch (s.provider.protocol) {
      ApiProtocol.anthropic => AnthropicClient(
          apiKey: s.apiKey,
          model: s.model,
          baseUrl: s.baseUrl,
          httpClient: httpClient,
        ),
      ApiProtocol.openAiCompatible => OpenAiCompatibleClient(
          apiKey: s.apiKey,
          model: s.model,
          baseUrl: s.baseUrl,
          httpClient: httpClient,
        ),
      ApiProtocol.ollama => OllamaClient(
          apiKey: s.apiKey,
          model: s.model,
          baseUrl: s.baseUrl,
          httpClient: httpClient,
        ),
    };

const _privatePrefix = '_';

const _anthropicContentKey = '_anthropic_content';

abstract class _HttpChatModel implements ChatModel {
  _HttpChatModel({
    required this.apiKey,
    required this.model,
    required String baseUrl,
    http.Client? httpClient,
  })  : baseUri = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
        _http = httpClient ?? http.Client();

  static const timeout = Duration(seconds: 90);

  final String apiKey;
  final String model;
  final Uri baseUri;
  final http.Client _http;

  Map<String, String> get headers;

  Future<Map<String, dynamic>> post(String path, Object body) => _send(
        () => _http.post(baseUri.resolve(path),
            headers: headers, body: jsonEncode(body)),
      );

  Future<Map<String, dynamic>> get(String path) =>
      _send(() => _http.get(baseUri.resolve(path), headers: headers));

  Future<Map<String, dynamic>> _send(
      Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      throw const AiException('The AI service did not answer in time.');
    } catch (e) {
      throw AiException('Could not reach the AI service: $e');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      decoded = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (decoded is Map<String, dynamic>) return decoded;
      throw const AiException('The AI service sent an invalid response.');
    }
    throw AiException(
      _friendlyError(response.statusCode, _errorMessage(decoded)),
      statusCode: response.statusCode,
    );
  }

  static String? _errorMessage(Object? decoded) {
    Object? error = decoded;
    if (error is List && error.isNotEmpty) error = error.first;
    if (error is Map && error['error'] != null) error = error['error'];
    if (error is Map && error['message'] is String) {
      return error['message'] as String;
    }
    if (error is String && error.isNotEmpty) return error;
    return null;
  }

  static String _friendlyError(int status, String? detail) {
    final base = switch (status) {
      400 => 'The AI service rejected the request',
      401 || 403 => 'The API key was rejected – check it in Settings',
      404 => 'The model or address was not found – check them in Settings',
      429 => 'Rate limit reached – wait a moment and try again',
      529 => 'The AI service is overloaded – try again later',
      >= 500 => 'The AI service is having problems – try again later',
      _ => 'The AI service returned an error ($status)',
    };
    return detail == null || detail.isEmpty ? '$base.' : '$base: $detail';
  }
}

class OpenAiCompatibleClient extends _HttpChatModel {
  OpenAiCompatibleClient({
    required super.apiKey,
    required super.model,
    required super.baseUrl,
    super.httpClient,
  });

  @override
  Map<String, String> get headers => _bearerHeaders(apiKey);

  @override
  Future<Map<String, dynamic>> complete(
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools,
  ) async {
    final response = await post('chat/completions', {
      'model': model,
      'messages': [
        for (final m in messages)
          {
            for (final e in m.entries)
              if (!e.key.startsWith(_privatePrefix)) e.key: e.value,
          },
      ],
      if (tools.isNotEmpty) 'tools': tools,
      if (tools.isNotEmpty) 'tool_choice': 'auto',
    });
    final choices = response['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiException('The model returned no answer.');
    }
    final message = (choices.first as Map)['message'];
    if (message is! Map) {
      throw const AiException('The model returned an unexpected answer.');
    }
    return Map<String, dynamic>.from(message);
  }

  @override
  Future<List<String>> listModels() async {
    final response = await get('models');
    final data = response['data'] ?? response['models'];
    if (data is! List) return const [];
    return [
      for (final entry in data)
        if (entry is Map && (entry['id'] ?? entry['name']) is String)
          ((entry['id'] ?? entry['name']) as String)
              .replaceFirst('models/', ''),
    ];
  }
}

class OllamaClient extends _HttpChatModel {
  OllamaClient({
    required String apiKey,
    required String model,
    required String baseUrl,
    http.Client? httpClient,
  }) : super(
          apiKey: apiKey,
          model: model,
          baseUrl: _ollamaServerUrl(baseUrl),
          httpClient: httpClient,
        );

  @override
  Map<String, String> get headers => _bearerHeaders(apiKey);

  @override
  Future<Map<String, dynamic>> complete(
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools,
  ) async {
    final response = await post('api/chat', {
      'model': model,
      'stream': false,
      'options': {
        'temperature': 0.0,
        'num_ctx': 1024,
        'num_predict': 80,
      },
      'messages': [
        for (final message in messages) _toOllamaMessage(message),
      ],
      if (tools.isNotEmpty) 'tools': tools,
    });
    final message = response['message'];
    if (message is! Map) {
      throw const AiException('The model returned an unexpected answer.');
    }

    final calls = message['tool_calls'];
    return {
      'role': message['role'] ?? 'assistant',
      'content': message['content'] ?? '',
      if (calls is List)
        'tool_calls': [
          for (var i = 0; i < calls.length; i++)
            if (calls[i] is Map && calls[i]['function'] is Map)
              {
                'id': calls[i]['id'] ?? 'ollama_$i',
                'type': 'function',
                'function': calls[i]['function'],
              },
        ],
    };
  }

  Map<String, dynamic> _toOllamaMessage(Map<String, dynamic> message) => {
        for (final entry in message.entries)
          if (!entry.key.startsWith(_privatePrefix) &&
              entry.key != 'tool_call_id')
            entry.key: entry.key == 'tool_calls' && entry.value is List
                ? [
                    for (final call in entry.value as List)
                      if (call is Map && call['function'] is Map)
                        {'function': call['function']},
                  ]
                : entry.value,
      };

  @override
  Future<List<String>> listModels() async {
    final response = await get('api/tags');
    final models = response['models'];
    if (models is! List) return const [];
    return [
      for (final entry in models)
        if (entry is Map && (entry['name'] ?? entry['model']) is String)
          (entry['name'] ?? entry['model']) as String,
    ];
  }
}

class AnthropicClient extends _HttpChatModel {
  AnthropicClient({
    required super.apiKey,
    required super.model,
    required super.baseUrl,
    super.httpClient,
  });

  static const apiVersion = '2026-10-21';
  static const fallbackBeta = 'server-side-fallback-2026-07-01';
  static const maxTokens = 16000;

  static const _fallbackModels = {
    'claude-fable-5-1',
    'claude-fable-5',
    'claude-opus-5-5',
    'claude-opus-5',
    'claude-sonnet-5-5',
  };

  bool get _useFallbacks => _fallbackModels.contains(model);

  @override
  Map<String, String> get headers => {
        'Content-Type': 'application/json',
        'x-api-key': apiKey,
        'anthropic-version': apiVersion,
        if (_useFallbacks) 'anthropic-beta': fallbackBeta,
      };

  @override
  Future<Map<String, dynamic>> complete(
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools,
  ) async {
    final system = messages
        .where((m) => m['role'] == 'system')
        .map((m) => m['content'])
        .whereType<String>()
        .join('\n\n');
    final response = await post('messages', {
      'model': model,
      'max_tokens': maxTokens,
      if (system.isNotEmpty) 'system': system,
      'messages': toAnthropicMessages(messages),
      if (tools.isNotEmpty)
        'tools': [
          for (final t in tools)
            {
              'name': t['function']['name'],
              'description': t['function']['description'],
              'input_schema': t['function']['parameters'],
            },
        ],
      if (_useFallbacks) 'fallbacks': 'default',
    });
    return fromAnthropicResponse(response);
  }

  static List<Map<String, dynamic>> toAnthropicMessages(
      List<Map<String, dynamic>> messages) {
    final out = <Map<String, dynamic>>[];
    List<Map<String, dynamic>>? pendingResults;

    void flushResults() {
      if (pendingResults != null) {
        out.add({'role': 'user', 'content': pendingResults});
        pendingResults = null;
      }
    }

    for (final m in messages) {
      switch (m['role']) {
        case 'system':
          continue;
        case 'tool':
          (pendingResults ??= []).add({
            'type': 'tool_result',
            'tool_use_id': m['tool_call_id'],
            'content': '${m['content'] ?? ''}',
          });
        case 'assistant':
          flushResults();
          final original = m[_anthropicContentKey];
          out.add({
            'role': 'assistant',
            'content': original is List ? original : _assistantBlocks(m),
          });
        default:
          flushResults();
          out.add({'role': 'user', 'content': '${m['content'] ?? ''}'});
      }
    }
    flushResults();
    return out;
  }

  static List<Map<String, dynamic>> _assistantBlocks(Map<String, dynamic> m) {
    final blocks = <Map<String, dynamic>>[];
    final text = m['content'];
    if (text is String && text.isNotEmpty) {
      blocks.add({'type': 'text', 'text': text});
    }
    final calls = m['tool_calls'];
    if (calls is List) {
      for (final call in calls.whereType<Map>()) {
        final function = call['function'] as Map? ?? const {};
        Object? input = function['arguments'];
        if (input is String) {
          try {
            input = jsonDecode(input);
          } catch (_) {
            input = const <String, dynamic>{};
          }
        }
        blocks.add({
          'type': 'tool_use',
          'id': call['id'],
          'name': function['name'],
          'input': input is Map ? input : const <String, dynamic>{},
        });
      }
    }
    return blocks;
  }

  static Map<String, dynamic> fromAnthropicResponse(
      Map<String, dynamic> response) {
    if (response['stop_reason'] == 'refusal') {
      final details = response['stop_details'];
      final category = details is Map ? details['category'] : null;
      throw AiException(category == null
          ? 'The model declined this request.'
          : 'The model declined this request ($category).');
    }
    final content = response['content'];
    if (content is! List) {
      throw const AiException('The model returned an unexpected answer.');
    }
    final text = content
        .whereType<Map>()
        .where((b) => b['type'] == 'text')
        .map((b) => b['text'])
        .whereType<String>()
        .join();
    final calls = [
      for (final b in content.whereType<Map>())
        if (b['type'] == 'tool_use')
          {
            'id': b['id'],
            'type': 'function',
            'function': {
              'name': b['name'],
              'arguments': jsonEncode(b['input'] ?? const {}),
            },
          },
    ];
    return {
      'role': 'assistant',
      'content': text,
      if (calls.isNotEmpty) 'tool_calls': calls,
      _anthropicContentKey: content,
    };
  }

  @override
  Future<List<String>> listModels() async {
    final response = await get('models?limit=100');
    final data = response['data'];
    if (data is! List) return const [];
    return [
      for (final entry in data)
        if (entry is Map && entry['id'] is String) entry['id'] as String,
    ];
  }
}

Map<String, String> _bearerHeaders(String apiKey) {
  final token = apiKey
      .trim()
      .replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '')
      .trim();
  return {
    'Content-Type': 'application/json',
    if (token.isNotEmpty) 'Authorization': 'Bearer $token',
  };
}

String _ollamaServerUrl(String baseUrl) {
  final normalized = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
  final uri = Uri.parse(normalized);
  final path = uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
  if (path.length >= 2 &&
      path[path.length - 2] == 'api' &&
      path.last == 'chat') {
    path.removeRange(path.length - 2, path.length);
  }
  return uri.replace(pathSegments: path).toString();
}

String pickDefaultModel(AiProvider provider, List<String> models) {
  if (models.isEmpty) return '';
  if (provider.defaultModel.isNotEmpty &&
      models.contains(provider.defaultModel)) {
    return provider.defaultModel;
  }
  if (provider == AiProvider.gemini) {
    final candidates = models.where((m) {
      final l = m.toLowerCase();
      return l.contains('flash') &&
          !RegExp(r'lite|image|tts|live|audio|embedding|preview|exp')
              .hasMatch(l);
    }).toList()
      ..sort();
    if (candidates.isNotEmpty) return candidates.last;
  }
  return '';
}

List<String> chatModelsOnly(List<String> models) => models
    .where((m) => !RegExp(
            r'embed|imagen|veo|tts|whisper|dall-e|moderation|transcribe|audio|realtime|aqa|learnlm|guard')
        .hasMatch(m.toLowerCase()))
    .toList()
  ..sort();
