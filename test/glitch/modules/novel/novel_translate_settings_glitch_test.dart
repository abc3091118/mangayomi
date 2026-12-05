import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/novel/novel_translate_view_glitch.dart';
import 'package:mangayomi/glitch/modules/reader_common/page_translate_settings_glitch.dart';
import 'package:mangayomi/glitch/providers/novel_translation_queue_glitch.dart';
import 'package:mangayomi/glitch/repositories/novel_translation_store_glitch.dart';
import 'package:mangayomi/glitch/services/translate/ai_api_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shiori/shiori.dart';

class _Setting extends PageTranslateNotifierGlitch {
  _Setting([this.value = const PageTranslateSettingGlitch(enabled: true)]);
  final PageTranslateSettingGlitch value;
  @override
  Future<PageTranslateSettingGlitch> build() async => value;
  @override
  Future<void> set(PageTranslateSettingGlitch value) async =>
      state = AsyncData(value);
}

class _Assistant extends RemoteUpscaleConfigNotifierGlitch {
  _Assistant(this.url);
  final String url;
  @override
  Future<RemoteUpscaleConfigGlitch> build() async =>
      RemoteUpscaleConfigGlitch(url: url);
}

class _Queue extends NovelTranslationQueueGlitch {
  @override
  Future<List<NovelTranslationJobGlitch>> build() async => [];
}

class _SeriesSetting extends PageTranslateOverrideGlitch {
  _SeriesSetting() : super(2);
  @override
  Future<PageTranslateSettingGlitch?> build() async => null;
}

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';
  @override
  Future<String?> getApplicationCachePath() async => '$path/cache';
  @override
  Future<String?> getTemporaryPath() async => '$path/tmp';
}

void main() {
  testWidgets('novel toggle opts into assistant and retains language choices', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [pageTranslateProviderGlitch.overrideWith(_Setting.new)],
    );
    addTearDown(container.dispose);
    await container.read(pageTranslateProviderGlitch.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: PageTranslateTilesGlitch(novel: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Translation'), findsOneWidget);
    expect(find.text('Overlay translation'), findsNothing);
    expect(find.text('Glitch Assistant'), findsOneWidget);
    expect(
      tester.widget<ShioriSwitchRow>(find.byType(ShioriSwitchRow)).value,
      isFalse,
    );
    await tester.tap(find.byType(ShioriSwitchRow));
    await tester.pumpAndSettle();
    expect(
      container.read(pageTranslateProviderGlitch).requireValue.useAssistant,
      isTrue,
    );
    await tester.tap(find.text('Translation language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Korean'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ShioriSwitchRow));
    await tester.pumpAndSettle();
    final value = container.read(pageTranslateProviderGlitch).requireValue;
    expect(value.enabled, isFalse);
    expect(value.target, 'ko');
    expect(value.useAssistant, isTrue);
  });

  for (final translator in ['assistant', 'openai', 'claude']) {
    for (final novel in [true, false]) {
      testWidgets(
        '${novel ? 'novel' : 'manga'} switch shows and turns translation off '
        'with $translator',
        (tester) async {
          final container = ProviderContainer(
            overrides: [
              pageTranslateProviderGlitch.overrideWith(
                () => _Setting(
                  PageTranslateSettingGlitch(
                    enabled: true,
                    translator: translator,
                  ),
                ),
              ),
            ],
          );
          addTearDown(container.dispose);
          await container.read(pageTranslateProviderGlitch.future);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                home: Scaffold(body: PageTranslateTilesGlitch(novel: novel)),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final row = find.byType(ShioriSwitchRow).first;
          expect(tester.widget<ShioriSwitchRow>(row).value, isTrue);
          await tester.tap(row);
          await tester.pumpAndSettle();
          final value = container
              .read(pageTranslateProviderGlitch)
              .requireValue;
          expect(value.enabled, isFalse);
          expect(value.translator, translator);
          expect(tester.widget<ShioriSwitchRow>(row).value, isFalse);
        },
      );
    }

    testWidgets(
      'turning the novel switch off shows the original and stops requests '
      'with $translator',
      (tester) async {
        final previousHttp = HttpOverrides.current;
        final previousPaths = PathProviderPlatform.instance;
        final endpoints = {...aiApiEndpointsGlitch};
        HttpOverrides.global = null;
        var requests = 0;
        final server = await tester.runAsync(() async {
          final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
          server.listen((request) async {
            final body = jsonDecode(await utf8.decoder.bind(request).join());
            requests++;
            final user = switch (request.uri.path) {
              '/v1/responses' => body['input'][1]['content'] as String,
              '/v1/messages' => body['messages'][0]['content'] as String,
              _ => null,
            };
            final reply = user == null
                ? {
                    'texts': [
                      for (final t in body['texts'] as List) 'translated $t',
                    ],
                  }
                : (texts) {
                    final segments = jsonEncode({
                      'segments': [
                        for (var i = 0; i < texts.length; i++)
                          {'id': i, 'text': 'translated ${texts[i]}'},
                      ],
                    });
                    return request.uri.path == '/v1/responses'
                        ? {
                            'status': 'completed',
                            'output': [
                              {
                                'type': 'message',
                                'content': [
                                  {'type': 'output_text', 'text': segments},
                                ],
                              },
                            ],
                          }
                        : {
                            'stop_reason': 'end_turn',
                            'content': [
                              {'type': 'text', 'text': segments},
                            ],
                          };
                  }([
                    for (final m in RegExp(
                      r'"text":"([^"]+)"',
                    ).allMatches(user))
                      m.group(1)!,
                  ]);
            request.response
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(reply));
            try {
              await request.response.close();
            } catch (_) {}
          });
          return server;
        });
        final directory = await tester.runAsync(
          () => Directory.systemTemp.createTemp('novel-translate-switch-'),
        );
        final base = 'http://127.0.0.1:${server!.port}';
        PathProviderPlatform.instance = _Paths(directory!.path);
        for (final provider in ['openai', 'claude']) {
          aiApiEndpointsGlitch[provider] = Uri.parse('$base/v1/');
          aiApiPresetKeyGlitch(provider, 'sk-test');
        }
        await tester.runAsync(() => Zone.root.run(aiApiSettingGlitch.load));
        final manga = Manga.fromJson({
          'id': 2,
          'name': 'novel',
          'favorite': true,
          'status': 0,
          'itemType': 2,
          'sourceId': 1,
          'source': 'test',
          'lang': 'ja',
          'link': 'series',
        });
        final chapter = Chapter(id: 1, mangaId: 2, name: 'chapter', url: 'c')
          ..manga.value = manga;
        final container = ProviderContainer(
          overrides: [
            novelTranslationStoreProviderGlitch.overrideWithValue(
              NovelTranslationStoreGlitch(() async => directory),
            ),
            pageTranslateOverrideProviderGlitch(2)
                .overrideWith(_SeriesSetting.new),
            novelTranslationQueueProviderGlitch.overrideWith(_Queue.new),
            pageTranslateProviderGlitch.overrideWith(
              () => _Setting(
                PageTranslateSettingGlitch(
                  enabled: true,
                  source: 'ja',
                  target: 'ko',
                  translator: translator,
                ),
              ),
            ),
            remoteUpscaleConfigProviderGlitch.overrideWith(
              () => _Assistant(base),
            ),
          ],
        );
        addTearDown(() async {
          await server.close(force: true);
          container.dispose();
          aiApiEndpointsGlitch = endpoints;
          aiApiPresetKeyGlitch(null);
          PathProviderPlatform.instance = previousPaths;
          HttpOverrides.global = previousHttp;
          await directory.delete(recursive: true);
        });
        await container.read(pageTranslateProviderGlitch.future);
        await container.read(remoteUpscaleConfigProviderGlitch.future);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              builder: BotToastInit(),
              home: Scaffold(
                body: Column(
                  children: [
                    const PageTranslateTilesGlitch(novel: true),
                    NovelTranslateViewGlitch(
                      chapter: chapter,
                      html: '<p>first</p>',
                      builder: (text) =>
                          Text(text ?? 'loading', key: const ValueKey('body')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        Future<void> tick() async {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }

        String body() =>
            tester.widget<Text>(find.byKey(const ValueKey('body'))).data!;
        final row = find.byType(ShioriSwitchRow).first;
        expect(tester.widget<ShioriSwitchRow>(row).value, isTrue);
        for (var i = 0; i < 2000 && !body().contains('translated'); i++) {
          await tick();
        }
        expect(body(), contains('translated first'));
        expect(requests, 1);
        await tester.tap(row);
        await tester.pump();
        expect(tester.widget<ShioriSwitchRow>(row).value, isFalse);
        expect(body(), '<p>first</p>');
        for (var i = 0; i < 5; i++) {
          await tick();
        }
        expect(requests, 1);
        expect(body(), '<p>first</p>');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
