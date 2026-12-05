import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mangayomi/glitch/services/translate/ai_api_glitch.dart';
import 'package:mangayomi/glitch/services/translate/download_translate_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'serve_glitch.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late File image;
  late PathProviderPlatform previous;
  late Map<String, Uri> endpoints;
  var recognized = 0;
  var translated = 0;
  HttpOverrides? previousHttp;
  const channel = MethodChannel('glitch/page_translate');

  setUp(() async {
    previousHttp = HttpOverrides.current;
    HttpOverrides.global = null;
    directory = Directory.systemTemp.createTempSync('page-cache');
    previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(directory.path);
    endpoints = {...aiApiEndpointsGlitch};
    image = File('${directory.path}/page.png')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 100, height: 200)));
    recognized = 0;
    translated = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'recognize') {
            recognized++;
            return [
              {'x': 0.1, 'y': 0.1, 'w': 0.05, 'h': 0.3, 'text': '一'},
            ];
          }
          throw StateError(call.method);
        });
    final server = await serveGlitch((request) async {
      translated++;
      final body = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, dynamic>;
      final system = body['system'] as String;
      request.response
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'stop_reason': 'end_turn',
            'content': [
              {
                'type': 'text',
                'text': jsonEncode({
                  'segments': [
                    {
                      'id': 0,
                      'text': system.contains('polite') ? 'polite' : 'plain',
                    },
                  ],
                }),
              },
            ],
          }),
        )
        ..close();
    });
    aiApiEndpointsGlitch['claude'] = Uri.parse(
      'http://${server.address.host}:${server.port}/v1/',
    );
    aiApiPresetKeyGlitch('claude', 'sk-test');
    await aiApiSettingGlitch.save(const AiApiSettingGlitch());
  });
  tearDown(() {
    HttpOverrides.global = previousHttp;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    aiApiEndpointsGlitch = endpoints;
    aiApiPresetKeyGlitch(null);
    PathProviderPlatform.instance = previous;
    directory.deleteSync(recursive: true);
  });

  Future<List<TranslatedBlockGlitch>> run(String target) => translatePageGlitch(
    image.path,
    source: 'ja',
    target: target,
    translator: 'claude',
  );

  test('OCR is cached separately from translations', () async {
    final first = await run('ko');
    expect(first.single.source, '一');
    expect(first.single.target, 'plain');
    expect(recognized, 1);
    expect(translated, 1);

    final again = await run('ko');
    expect(again.single.target, 'plain');
    expect(recognized, 1);
    expect(translated, 1);

    final english = await run('en');
    expect(english.single.target, 'plain');
    expect(recognized, 1);
    expect(translated, 2);

    await aiApiSettingGlitch.save(
      const AiApiSettingGlitch(mangaInstructions: 'Use polite speech.'),
    );
    final polite = await run('ko');
    expect(polite.single.target, 'polite');
    expect(recognized, 1);
    expect(translated, 3);

    await aiApiSettingGlitch.save(
      const AiApiSettingGlitch(models: {'claude': 'claude-haiku-5-5'}),
    );
    await run('ko');
    expect(recognized, 1);
    expect(translated, 4);
    expect(
      Directory('${directory.path}/glitch_translate/ocr-v1').listSync(),
      hasLength(1),
    );
  });

  test('clearing the cache recognizes and translates again', () async {
    await run('ko');
    await run('ko');
    expect(recognized, 1);
    expect(translated, 1);
    final markers = Directory('${directory.path}/glitch_translate/chapters-v2')
      ..createSync(recursive: true);
    final baseline = File(
      '${directory.path}/glitch_translate/downloads_baseline.json',
    )..writeAsStringSync('[3]');
    await clearPageTranslateCacheGlitch();
    expect(markers.existsSync(), isFalse);
    expect(baseline.readAsStringSync(), '[3]');
    baseline.deleteSync();
    await clearDownloadTranslationsGlitch();
    expect(baseline.existsSync(), isFalse, reason: 'no baseline is invented');
    await run('ko');
    expect(recognized, 2);
    expect(translated, 2);
  });

  test('settings keep old assistant flags and new fields apart', () {
    final old = PageTranslateSettingGlitch.fromJson({
      'enabled': true,
      'assistant': true,
      'source': 'ja',
      'target': 'ko',
    });
    expect(old.ocr, 'assistant:nova');
    expect(old.translator, 'assistant');
    expect(old.useAssistant, isTrue);
    expect(old.toJson().keys, ['enabled', 'assistant', 'source', 'target']);

    final file = PageTranslateSettingGlitch.fromJson({
      'enabled': true,
      'assistant': false,
      'source': null,
      'target': null,
      'ocr': 'device:nova',
      'translator': 'openai',
    });
    expect(file.ocr, 'device:nova');
    expect(file.translator, 'openai');
    expect(file.useAssistant, isFalse);
    expect(file.cloudTranslator, isTrue);
    expect(file.toJson()['assistant'], isFalse);

    final merged = PageTranslateSettingGlitch.fromJson({
      'enabled': true,
      'assistant': false,
      'source': 'ja',
      'target': 'en',
    }).mergeLocalGlitch(file);
    expect(merged.ocr, 'device:nova');
    expect(merged.translator, 'openai');
    expect(merged.target, 'en');

    final toAssistant = PageTranslateSettingGlitch.fromJson({
      'enabled': true,
      'assistant': true,
      'source': null,
      'target': null,
    }).mergeLocalGlitch(file);
    expect(toAssistant.translator, 'assistant');
    expect(toAssistant.ocr, 'device:nova');
  });
}
