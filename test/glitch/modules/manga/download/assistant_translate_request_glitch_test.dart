import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/glitch/modules/manga/download/assistant_translate_request_glitch.dart';
import 'package:mangayomi/glitch/providers/novel_translation_queue_glitch.dart';
import 'package:mangayomi/glitch/repositories/download_status_glitch.dart';
import 'package:mangayomi/glitch/repositories/novel_translation_store_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_client_glitch.dart';
import 'package:mangayomi/glitch/services/translate/download_translate_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/manga/download/download_page_widget.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/services/downloaded_chapter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shiori/shiori.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _NoTranslations extends NovelTranslationQueueGlitch {
  @override
  Future<List<NovelTranslationJobGlitch>> build() async => [];
}

class _Nova extends PageTranslateNotifierGlitch {
  @override
  Future<PageTranslateSettingGlitch> build() async =>
      const PageTranslateSettingGlitch(
        enabled: true,
        source: 'ja',
        target: 'en',
        ocr: 'assistant:nova',
      );
}

class _English extends L10nLocaleState {
  @override
  Locale build() => const Locale('en');
}

Manga _manga(ItemType itemType) => Manga(
  id: 7,
  artist: null,
  author: null,
  genre: null,
  imageUrl: null,
  lang: 'ja',
  link: null,
  name: 'Work',
  status: Status.unknown,
  description: null,
  sourceId: null,
  source: 'Src',
  itemType: itemType,
);

void main() {
  late Directory directory;
  late HttpOverrides? previousHttp;
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    previousHttp = HttpOverrides.current;
    HttpOverrides.global = null;
    assistantClientResetGlitch();
    await Isar.initializeIsarCore(download: true);
    directory = Directory.systemTemp.createTempSync('assistant_translate_');
    PathProviderPlatform.instance = _Paths(directory.path);
    RemoteUpscaleConfigStoreGlitch.reset();
    RemoteUpscaleConfigStoreGlitch.fileProvider = () async =>
        File('${directory.path}/assistant.json');
    app.isar = await StorageProvider().initDB(directory.path);
    app.isar.writeTxnSync(() => app.isar.settings.putSync(Settings()));
  });
  tearDown(() async {
    assistantClientResetGlitch();
    RemoteUpscaleConfigStoreGlitch.reset();
    await dbWriteQueue.run(() {});
    if (app.isar.isOpen) await app.isar.close(deleteFromDisk: true);
    directory.deleteSync(recursive: true);
    HttpOverrides.global = previousHttp;
  });

  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(done(), isTrue);
  }

  testWidgets(
    'a downloaded manga chapter lists the assistant request between send '
    'and delete, and says when there is no assistant address',
    (tester) async {
      final chapter = Chapter(id: 3, mangaId: 7, name: 'Ch 1')
        ..manga.value = _manga(ItemType.manga);
      app.isar.writeTxnSync(
        () => app.isar.downloads.putSync(
          Download(
            id: 3,
            succeeded: 2,
            failed: 0,
            total: 2,
            isDownload: true,
            isStartDownload: false,
          ),
        ),
      );
      final subscription = await tester.runAsync(() async {
        final ready = Completer<void>();
        final subscription = watchDownloadByChapterIdGlitch(3).listen((_) {
          if (!ready.isCompleted) ready.complete();
        });
        await ready.future;
        return subscription;
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            novelTranslationQueueProviderGlitch.overrideWith(
              _NoTranslations.new,
            ),
          ],
          child: MaterialApp(
            builder: BotToastInit(),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: ChapterPageDownload(chapter: chapter)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(IconButton));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<ShioriMenuEntry>(find.byType(ShioriMenuEntry))
            .map((entry) => entry.item.label)
            .toList(),
        ['Send', 'Request assistant translation', 'Delete'],
      );
      final menuContext = tester.element(find.byType(ChapterPageDownload));
      final novel = Chapter(id: 4, mangaId: 7, name: 'Ch 2')
        ..manga.value = _manga(ItemType.novel);
      expect(assistantTranslateMenuItemsGlitch(menuContext, novel), isEmpty);

      await tester.tap(find.text('Request assistant translation'));
      await until(
        tester,
        () => find.text('No Glitch Assistant address.').evaluate().isNotEmpty,
      );
      expect(assistantTranslateRequestsGlitch, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => subscription!.cancel());
      await tester.pump();
    },
  );

  testWidgets(
    'the request sends every downloaded page with the reader keys once, '
    'marks the chapter, and reports a failed assistant',
    (tester) async {
      final bodies = <Map<String, dynamic>>[];
      final server = await tester.runAsync(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((request) async {
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          bodies.add(body as Map<String, dynamic>);
          request.response.write(
            jsonEncode({
              'blocks': [
                {
                  'rect': [.1, .1, .2, .5],
                  'text': 'source',
                  'translation': 'translated',
                },
              ],
              'page_hash': 'h' * 64,
            }),
          );
          await request.response.close();
        });
        return server;
      });
      File('${directory.path}/assistant.json').writeAsStringSync(
        jsonEncode({'url': 'http://127.0.0.1:${server!.port}'}),
      );
      final downloaded = Directory('${directory.path}/downloaded')
        ..createSync();
      final pages = [
        for (var i = 1; i <= 2; i++)
          File('${downloaded.path}/00$i.jpg')..writeAsBytesSync([i]),
      ];
      final chapter = Chapter(id: 3, mangaId: 7, name: 'Ch 1')
        ..manga.value = _manga(ItemType.manga);
      late BuildContext context;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pageTranslateProviderGlitch.overrideWith(_Nova.new),
            l10nLocaleStateProvider.overrideWith(_English.new),
          ],
          child: MaterialApp(
            builder: BotToastInit(),
            home: Builder(
              builder: (c) {
                context = c;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      Future<void> request() => requestAssistantTranslationGlitch(
        context,
        chapter,
        find: (_) async =>
            DownloadedChapter.fromPages(downloaded, pageFiles: pages),
      );
      await tester.runAsync(() => Future.wait([request(), request()]));
      await tester.pump();
      expect(bodies, hasLength(2));
      for (final body in bodies) {
        expect(body['series'], 'Src/Work');
        expect(body['chapter'], 'Ch 1');
        expect(body['target'], 'en');
      }
      expect([for (final body in bodies) body['page']], [0, 1]);
      await until(
        tester,
        () => find
            .text('Assistant translation done · Ch 1')
            .evaluate()
            .isNotEmpty,
      );
      final marker = await tester.runAsync(
        () => downloadTranslationMarkerGlitch(
          3,
          source: 'ja',
          target: 'en',
          ocr: 'assistant:nova',
          assistant: 'http://127.0.0.1:${server.port}',
        ),
      );
      expect(marker!.existsSync(), isTrue);

      await tester.runAsync(request);
      expect(bodies, hasLength(2), reason: 'cached pages are not sent again');

      await tester.runAsync(() => server.close(force: true));
      pages.first.writeAsBytesSync([9]);
      await tester.runAsync(request);
      await tester.pump();
      await until(
        tester,
        () => find
            .text('Assistant translation failed · Ch 1')
            .evaluate()
            .isNotEmpty,
      );
      expect(assistantTranslateRequestsGlitch, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
