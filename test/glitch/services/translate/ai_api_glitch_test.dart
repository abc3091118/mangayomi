import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/services/translate/ai_api_glitch.dart';

import 'serve_glitch.dart';

void main() {
  late Map<String, Uri> previous;
  setUp(() => previous = {...aiApiEndpointsGlitch});
  tearDown(() => aiApiEndpointsGlitch = previous);

  Future<void> serve(
    String provider,
    Future<void> Function(HttpRequest request) handler,
  ) async {
    final server = await serveGlitch(handler);
    aiApiEndpointsGlitch[provider] = Uri.parse(
      'http://${server.address.host}:${server.port}/v1/',
    );
  }

  void reply(HttpRequest request, Object body, {int status = 200}) {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body))
      ..close();
  }

  test('claude: one request per page, segments restored by id', () async {
    final bodies = <Map<String, dynamic>>[];
    final headers = <String, String?>{};
    await serve('claude', (request) async {
      headers['key'] = request.headers.value('x-api-key');
      headers['version'] = request.headers.value('anthropic-version');
      final body = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, dynamic>;
      bodies.add(body);
      reply(request, {
        'stop_reason': 'end_turn',
        'content': [
          {
            'type': 'text',
            'text': '```json\n{"segments":[{"id":2,"text":"둘"},{"id":0,"text":"하나"}]}\n```',
          },
        ],
      });
    });
    final out = await aiApiTranslateGlitch(
      'claude',
      ['一', '', '二'],
      key: 'sk-test',
      model: 'claude-opus-5-5',
      source: 'ja',
      target: 'ko',
      instructions: 'Keep tone.',
    );
    expect(out, ['하나', '', '둘']);
    expect(bodies, hasLength(1));
    expect(headers['key'], 'sk-test');
    expect(headers['version'], '2026-10-21');
    expect(bodies.single['model'], 'claude-opus-5-5');
    expect(bodies.single['system'], contains('manga speech bubbles'));
    expect(bodies.single['system'], contains('Keep tone.'));
    final user = (bodies.single['messages'] as List).single['content'];
    expect(jsonDecode(user as String)['segments'], [
      {'id': 0, 'text': '一'},
      {'id': 2, 'text': '二'},
    ]);
  });

  test('openai: responses API, retry once on 429 with Retry-After', () async {
    var calls = 0;
    await serve('openai', (request) async {
      calls++;
      await utf8.decoder.bind(request).join();
      if (calls == 1) {
        request.response.headers.set('retry-after', '1');
        reply(request, {'error': 'rate'}, status: 429);
        return;
      }
      reply(request, {
        'status': 'completed',
        'output': [
          {
            'type': 'message',
            'content': [
              {
                'type': 'output_text',
                'text': '{"segments":[{"id":0,"text":"hello"}]}',
              },
            ],
          },
        ],
      });
    });
    final out = await aiApiTranslateGlitch(
      'openai',
      ['こんにちは'],
      key: 'k',
      model: 'gpt-6.2-astra',
      source: 'ja',
      target: 'en',
      instructions: '',
    );
    expect(out, ['hello']);
    expect(calls, 2);
  });

  test('refusals, missing segments and missing keys are errors', () async {
    await serve('claude', (request) async {
      await utf8.decoder.bind(request).join();
      reply(request, {
        'stop_reason': 'refusal',
        'content': [
          {'type': 'text', 'text': '{"segments":[]}'},
        ],
      });
    });
    await expectLater(
      aiApiTranslateGlitch(
        'claude',
        ['x'],
        key: 'k',
        model: 'm',
        source: 'ja',
        target: 'ko',
        instructions: '',
      ),
      throwsA(
        isA<HttpException>().having((e) => e.message, 'm', 'ai_api_declined'),
      ),
    );
    await serve('claude', (request) async {
      await utf8.decoder.bind(request).join();
      reply(request, {
        'stop_reason': 'end_turn',
        'content': [
          {'type': 'text', 'text': '{"segments":[{"id":0,"text":"a"}]}'},
        ],
      });
    });
    await expectLater(
      aiApiTranslateGlitch(
        'claude',
        ['x', 'y'],
        key: 'k',
        model: 'm',
        source: 'ja',
        target: 'ko',
        instructions: '',
      ),
      throwsA(
        isA<HttpException>().having((e) => e.message, 'm', 'ai_api_bad_reply'),
      ),
    );
    await expectLater(
      aiApiTranslateGlitch(
        'openai',
        ['x'],
        key: ' ',
        model: 'm',
        source: 'ja',
        target: 'ko',
        instructions: '',
      ),
      throwsA(
        isA<HttpException>().having(
          (e) => e.message,
          'm',
          'ai_api_key_missing',
        ),
      ),
    );
  });

  test('novel batches carry the previous passage as context', () async {
    final users = <String>[];
    await serve('openai', (request) async {
      final body = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, dynamic>;
      final user = (body['input'] as List).last['content'] as String;
      users.add(user);
      final text = user.substring(user.indexOf('{'));
      final ids = [
        for (final s in jsonDecode(text)['segments'] as List) s['id'] as int,
      ];
      reply(request, {
        'status': 'completed',
        'output': [
          {
            'type': 'message',
            'content': [
              {
                'type': 'output_text',
                'text': jsonEncode({
                  'segments': [
                    for (final id in ids) {'id': id, 'text': 't$id'},
                  ],
                }),
              },
            ],
          },
        ],
      });
    });
    final texts = List.generate(40, (i) => 'p$i');
    final out = await aiApiTranslateGlitch(
      'openai',
      texts,
      key: 'k',
      model: 'm',
      source: 'ja',
      target: 'ko',
      instructions: '',
      novel: true,
    );
    expect(out.length, 40);
    expect(out[0], 't0');
    expect(out[35], 't3');
    expect(users, hasLength(2));
    expect(users[1], contains('Previous passage'));
    expect(users[1], contains('p31'));
  });

  test('model lists follow pagination and filter retired models', () async {
    var page = 0;
    await serve('claude', (request) async {
      page++;
      expect(request.uri.queryParameters['limit'], '100');
      if (page == 1) {
        reply(request, {
          'data': [
            {'id': 'claude-opus-5-5', 'display_name': 'Opus 5.5'},
            {'id': 'old', 'lifecycle': 'retired'},
          ],
          'has_more': true,
          'last_id': 'old',
        });
      } else {
        expect(request.uri.queryParameters['after_id'], 'old');
        reply(request, {
          'data': [
            {'id': 'claude-sonnet-5-5'},
          ],
          'has_more': false,
        });
      }
    });
    final models = await aiApiModelsGlitch('claude', 'k');
    expect(models.map((m) => m.id), ['claude-opus-5-5', 'claude-sonnet-5-5']);
    expect(models.first.title, 'Opus 5.5');
  });

  test('settings never carry API keys and reject unknown providers', () {
    const setting = AiApiSettingGlitch(models: {'openai': 'gpt-6.2-sol'});
    expect(setting.toJson().keys, [
      'models',
      'manga_instructions',
      'novel_instructions',
    ]);
    expect(jsonEncode(setting.toJson()), isNot(contains('key')));
    expect(validAiApiSettingGlitch(setting.toJson()), isTrue);
    expect(
      validAiApiSettingGlitch({
        ...setting.toJson(),
        'models': {'openai': 'x', 'keys': 'y'},
      }),
      isFalse,
    );
    expect(validAiApiSettingGlitch({...setting.toJson(), 'key': 'z'}), isFalse);
    final parsed = AiApiSettingGlitch.fromJson({
      'models': {'claude': ' claude-haiku-5-5 ', 'other': 'x'},
    });
    expect(parsed.model('claude'), 'claude-haiku-5-5');
    expect(parsed.model('openai'), aiApiDefaultModelsGlitch['openai']!.first);
    expect(parsed.mangaInstructions, aiApiDefaultMangaInstructionsGlitch);
  });
}
