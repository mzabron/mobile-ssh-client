import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:mobile_ssh_client/ai/ai_settings.dart';
import 'package:mobile_ssh_client/ai/chat_clients.dart';

const tools = [
  {
    'type': 'function',
    'function': {
      'name': 'list_servers',
      'description': 'Lists servers.',
      'parameters': {'type': 'object', 'properties': {}, 'required': []},
    },
  },
];

http.Response json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

void main() {
  group('OpenAI-compatible client', () {
    test('uses the provider address and strips private fields', () async {
      late http.Request sent;
      final client = OpenAiCompatibleClient(
        apiKey: 'secret',
        model: 'gpt-x',
        baseUrl: 'https://api.openai.com/v1',
        httpClient: MockClient((r) async {
          sent = r;
          return json({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'hi'},
              },
            ],
          });
        }),
      );
      final reply = await client.complete([
        {'role': 'user', 'content': 'hello'},
        {'role': 'assistant', 'content': 'x', '_anthropic_content': []},
      ], tools);

      expect(sent.url.toString(), 'https://api.openai.com/v1/chat/completions');
      expect(sent.headers['Authorization'], 'Bearer secret');
      final body = jsonDecode(sent.body) as Map;
      expect(body['model'], 'gpt-x');
      expect(body['tool_choice'], 'auto');
      expect((body['messages'] as List)[1].containsKey('_anthropic_content'),
          isFalse);
      expect(reply['content'], 'hi');
    });

    test('works without a key (Ollama) and lists models', () async {
      late http.Request sent;
      final client = OpenAiCompatibleClient(
        apiKey: '',
        model: 'llama',
        baseUrl: 'http://192.168.1.10:11434/v1/',
        httpClient: MockClient((r) async {
          sent = r;
          return json({
            'data': [
              {'id': 'llama3.1'},
              {'id': 'models/gemini-x'},
            ],
          });
        }),
      );
      expect(await client.listModels(), ['llama3.1', 'gemini-x']);
      expect(sent.url.toString(), 'http://192.168.1.10:11434/v1/models');
      expect(sent.headers.containsKey('Authorization'), isFalse);
    });

    test('accepts a pasted Bearer token without duplicating the scheme',
        () async {
      late http.Request sent;
      final client = OpenAiCompatibleClient(
        apiKey: 'Bearer local-secret',
        model: 'qwen2.5',
        baseUrl: 'http://192.168.1.10:1234/v1/',
        httpClient: MockClient((r) async {
          sent = r;
          return json({'data': []});
        }),
      );

      await client.listModels();

      expect(sent.headers['Authorization'], 'Bearer local-secret');
    });

    test('errors become readable messages', () async {
      Future<AiException> error(int status, Object body) async {
        final client = OpenAiCompatibleClient(
          apiKey: 'k',
          model: 'm',
          baseUrl: 'https://x/v1/',
          httpClient: MockClient((_) async => json(body, status)),
        );
        try {
          await client.complete([], []);
        } on AiException catch (e) {
          return e;
        }
        fail('expected AiException');
      }

      final limited = await error(429, [
        {
          'error': {'message': 'Resource exhausted'},
        },
      ]);
      expect(limited.statusCode, 429);
      expect(limited.message, contains('Rate limit'));
      expect(limited.message, contains('Resource exhausted'));
      expect(
          (await error(401, {
            'error': {'message': 'bad key'}
          }))
              .message,
          contains('API key'));
    });
  });

  group('Ollama client', () {
    test('uses the native chat API, Bearer auth and tool calling', () async {
      late http.Request sent;
      final client = OllamaClient(
        apiKey: 'Bearer local-secret',
        model: 'qwen2.5-coder:1.5b',
        baseUrl: 'http://192.168.1.10:11434/api/chat',
        httpClient: MockClient((request) async {
          sent = request;
          return json({
            'message': {
              'role': 'assistant',
              'content': '',
              'tool_calls': [
                {
                  'function': {
                    'name': 'run_command',
                    'arguments': {'server': 'prod', 'command': 'ls'},
                  },
                },
              ],
            },
          });
        }),
      );

      final reply = await client.complete([
        {'role': 'user', 'content': 'List files.'},
      ], tools);

      expect(sent.url.toString(), 'http://192.168.1.10:11434/api/chat');
      expect(sent.headers['Authorization'], 'Bearer local-secret');
      final body = jsonDecode(sent.body) as Map;
      expect(body['model'], 'qwen2.5-coder:1.5b');
      expect(body['stream'], isFalse);
      expect(body['options'], {
        'temperature': 0.0,
        'num_ctx': 1024,
        'num_predict': 80,
      });
      expect(body['tools'], tools);
      expect(reply['tool_calls'].single['function']['arguments'], {
        'server': 'prod',
        'command': 'ls',
      });
    });

    test('lists models from the native tags endpoint', () async {
      late http.Request sent;
      final client = OllamaClient(
        apiKey: '',
        model: 'qwen2.5-coder:1.5b',
        baseUrl: 'http://192.168.1.10:11434',
        httpClient: MockClient((request) async {
          sent = request;
          return json({
            'models': [
              {'name': 'qwen2.5-coder:1.5b'},
            ],
          });
        }),
      );

      expect(await client.listModels(), ['qwen2.5-coder:1.5b']);
      expect(sent.url.toString(), 'http://192.168.1.10:11434/api/tags');
    });
  });

  group('Anthropic client', () {
    Map<String, dynamic> toolUseResponse() => {
          'stop_reason': 'tool_use',
          'content': [
            {'type': 'thinking', 'thinking': '', 'signature': 'sig'},
            {'type': 'text', 'text': 'Checking.'},
            {
              'type': 'tool_use',
              'id': 'toolu_1',
              'name': 'list_servers',
              'input': {},
            },
            {
              'type': 'tool_use',
              'id': 'toolu_2',
              'name': 'get_metrics',
              'input': {'server': 'prod'},
            },
          ],
        };

    test('sends the Messages API shape with version and fallback headers',
        () async {
      late http.Request sent;
      final client = AnthropicClient(
        apiKey: 'sk-ant',
        model: 'claude-opus-5-5',
        baseUrl: 'https://api.anthropic.com/v1/',
        httpClient: MockClient((r) async {
          sent = r;
          return json(toolUseResponse());
        }),
      );
      final reply = await client.complete([
        {'role': 'system', 'content': 'You are helpful.'},
        {'role': 'user', 'content': 'hi'},
      ], tools);

      expect(sent.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(sent.headers['x-api-key'], 'sk-ant');
      expect(sent.headers['anthropic-version'], '2026-10-21');
      expect(sent.headers['anthropic-beta'], 'server-side-fallback-2026-07-01');
      final body = jsonDecode(sent.body) as Map;
      expect(body['system'], 'You are helpful.');
      expect(body['fallbacks'], 'default');
      expect(body['max_tokens'], greaterThan(0));
      expect((body['tools'] as List).single['input_schema']['type'], 'object');
      expect(
          (body['messages'] as List).single, {'role': 'user', 'content': 'hi'});

      expect(reply['content'], 'Checking.');
      final calls = reply['tool_calls'] as List;
      expect(calls.map((c) => c['id']), ['toolu_1', 'toolu_2']);
      expect(jsonDecode(calls[1]['function']['arguments']), {'server': 'prod'});
    });

    test('no fallbacks for models without server-side fallback', () async {
      late http.Request sent;
      final client = AnthropicClient(
        apiKey: 'k',
        model: 'claude-haiku-5-5',
        baseUrl: 'https://api.anthropic.com/v1/',
        httpClient: MockClient((r) async {
          sent = r;
          return json({'stop_reason': 'end_turn', 'content': []});
        }),
      );
      await client.complete([
        {'role': 'user', 'content': 'hi'},
      ], const []);
      expect(sent.headers.containsKey('anthropic-beta'), isFalse);
      expect((jsonDecode(sent.body) as Map).containsKey('fallbacks'), isFalse);
    });

    test('history keeps the original content and merges tool results', () {
      final assistant =
          AnthropicClient.fromAnthropicResponse(toolUseResponse());
      final messages = AnthropicClient.toAnthropicMessages([
        {'role': 'system', 'content': 'sys'},
        {'role': 'user', 'content': 'check'},
        assistant,
        {'role': 'tool', 'tool_call_id': 'toolu_1', 'content': '{"a":1}'},
        {'role': 'tool', 'tool_call_id': 'toolu_2', 'content': '{"b":2}'},
      ]);

      expect(messages.map((m) => m['role']), ['user', 'assistant', 'user']);
      expect(identical(messages[1]['content'], toolUseResponse()['content']),
          isFalse);
      expect(messages[1]['content'], toolUseResponse()['content']);
      expect((messages[1]['content'] as List).first['signature'], 'sig');
      final results = messages[2]['content'] as List;
      expect(results.map((r) => r['tool_use_id']), ['toolu_1', 'toolu_2']);
      expect(results.first['type'], 'tool_result');
    });

    test('a refusal is reported as an error', () {
      expect(
        () => AnthropicClient.fromAnthropicResponse({
          'stop_reason': 'refusal',
          'stop_details': {'category': 'cyber'},
          'content': [],
        }),
        throwsA(isA<AiException>()
            .having((e) => e.message, 'message', contains('cyber'))),
      );
    });
  });

  group('provider settings', () {
    test('each provider remembers its own key, model and address', () async {
      final ai = AiSettings();
      expect(ai.provider, AiProvider.gemini);
      expect(ai.model, 'gemini-flash-latest');
      expect(ai.isConfigured, isFalse);
      await ai.setApiKey('g-key');
      expect(ai.isConfigured, isTrue);

      await ai.setProvider(AiProvider.ollama);
      expect(ai.apiKey, isEmpty);
      expect(ai.isConfigured, isFalse);
      await ai.setBaseUrl('http://10.0.0.5:11434/v1');
      await ai.setModel('llama3.1');
      expect(ai.baseUrl, 'http://10.0.0.5:11434/v1/');
      expect(ai.isConfigured, isTrue);

      await ai.setProvider(AiProvider.anthropic);
      expect(ai.model, 'claude-opus-5-5');
      expect(ai.baseUrl, 'https://api.anthropic.com/v1/');

      await ai.setProvider(AiProvider.gemini);
      expect(ai.apiKey, 'g-key');
    });

    test('the right client is created for each protocol', () async {
      final ai = AiSettings();
      expect(createChatModel(ai), isA<OpenAiCompatibleClient>());
      await ai.setProvider(AiProvider.anthropic);
      expect(createChatModel(ai), isA<AnthropicClient>());
      await ai.setProvider(AiProvider.ollama);
      expect(createChatModel(ai), isA<OllamaClient>());
    });

    test('default model picking', () {
      expect(pickDefaultModel(AiProvider.anthropic, ['claude-opus-5-5', 'x']),
          'claude-opus-5-5');
      expect(
          pickDefaultModel(AiProvider.gemini, [
            'gemini-3.5-flash-lite',
            'gemini-3.8-flash',
            'gemini-4-hydrogen'
          ]),
          'gemini-3.8-flash');
      expect(pickDefaultModel(AiProvider.openai, ['a', 'b']), '');
      expect(chatModelsOnly(['text-embedding-3', 'gpt-x', 'whisper-1']),
          ['gpt-x']);
    });
  });
}
