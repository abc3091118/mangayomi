import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:mangayomi/glitch/services/translate/ai_api_glitch.dart';
import 'package:mangayomi/glitch/services/translate/device_ocr_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';
import 'package:path_provider/path_provider.dart';

// flutter run -d macos -t tool/ocr_harness_glitch.dart --dart-define=PAGE=<png> --dart-define=BUNDLE=<unzipped apple-20 dir>
// Runs the on-device OCR path and a fake Claude server end to end, prints the overlay blocks as JSON, then exits.
const _page = String.fromEnvironment('PAGE');
const _bundle = String.fromEnvironment('BUNDLE');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  var code = 1;
  try {
    final store = UpscaleModelStoreGlitch.instance;
    await store.load();
    final root =
        '${(await getApplicationCacheDirectory()).path}/glitch_models/1/${store.platform}';
    final target = Directory('$root/$deviceOcrModelModeGlitch');
    if (!await target.exists()) {
      await Process.run('cp', ['-R', _bundle, target.path]);
    }
    store.installedModes.add(deviceOcrModelModeGlitch);
    stdout.writeln(
      'supported=${await deviceOcrSupportedGlitch()} ready=${await deviceOcrReadyGlitch()}',
    );
    final started = DateTime.now();
    final blocks = await deviceRecognizePageGlitch(_page);
    stdout.writeln(
      'ocr ${DateTime.now().difference(started).inMilliseconds} ms (first, includes model load), ${blocks.length} blocks',
    );
    final again = DateTime.now();
    await deviceRecognizePageGlitch(_page);
    stdout.writeln(
      'ocr ${DateTime.now().difference(again).inMilliseconds} ms (second)',
    );
    for (final b in blocks) {
      stdout.writeln(
        '  ${b.rect} ${b.vertical ? 'V' : 'H'} plain=${b.plain} ${jsonEncode(b.text)}',
      );
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      final user = (body['messages'] as List).single['content'] as String;
      final ids = [
        for (final s in jsonDecode(user)['segments'] as List) s['id'] as int,
      ];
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
                    for (final id in ids) {'id': id, 'text': 'T$id'},
                  ],
                }),
              },
            ],
          }),
        )
        ..close();
    });
    aiApiEndpointsGlitch['claude'] = Uri.parse(
      'http://127.0.0.1:${server.port}/v1/',
    );
    // ignore: invalid_use_of_visible_for_testing_member
    aiApiPresetKeyGlitch('claude', 'harness');
    final started2 = DateTime.now();
    final translated = await translatePageGlitch(
      _page,
      source: 'ja',
      target: 'ko',
      ocr: PageTranslateSettingGlitch.ocrDevice,
      translator: 'claude',
      onStage: (stage) => stdout.writeln('stage $stage'),
    );
    stdout.writeln(
      'translate ${DateTime.now().difference(started2).inMilliseconds} ms (OCR cached)',
    );
    stdout.writeln(jsonEncode([for (final b in translated) b.toJson()]));
    await server.close(force: true);
    code = translated.isNotEmpty ? 0 : 2;
  } catch (error, stack) {
    stdout.writeln('harness failed: $error\n$stack');
  }
  await stdout.flush();
  exit(code);
}
