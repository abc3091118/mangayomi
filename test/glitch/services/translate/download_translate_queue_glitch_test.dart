import 'package:mangayomi/glitch/repositories/download_store_glitch.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/glitch/providers/download_translate_setting_glitch.dart';
import 'package:mangayomi/glitch/services/reader/reading_session_glitch.dart';
import 'package:mangayomi/glitch/services/translate/download_translate_glitch.dart';
import 'package:mangayomi/glitch/services/translate/novel_translation_runtime_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/db.dart' as db;
import 'package:mangayomi/repositories/download_repository.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _Enabled extends DownloadTranslateSettingNotifierGlitch {
  @override
  Future<bool> build() async => true;
}

class _Runtime extends NovelTranslationRuntimeGlitch {
  int remaining = 0;
  int checks = 0;
  @override
  Future<bool> check({
    required int remaining,
    required bool foreground,
    required bool wifiOnly,
  }) async {
    checks++;
    this.remaining = remaining;
    return foreground || remaining > 0;
  }

  @override
  Future<void> close() async {
    remaining = 0;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => Isar.initializeIsarCore(download: true));

  test(
    'title override wakes skipped downloads and reader pause resumes',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'translate-queue',
      );
      final oldPaths = PathProviderPlatform.instance;
      final oldHttp = HttpOverrides.current;
      final oldConfig = RemoteUpscaleConfigStoreGlitch.current;
      final oldConfigFile = RemoteUpscaleConfigStoreGlitch.fileProvider;
      final oldSettingFile = PageTranslateSettingGlitch.file;
      PathProviderPlatform.instance = _Paths(directory.path);
      HttpOverrides.global = null;
      RemoteUpscaleConfigStoreGlitch.fileProvider = () async =>
          File('${directory.path}/assistant');
      PageTranslateSettingGlitch.file = () async =>
          File('${directory.path}/setting');
      final database = await Isar.open(
        [
          MangaSchema,
          ChapterSchema,
          DownloadSchema,
          SettingsSchema,
          SourceSchema,
        ],
        directory: directory.path,
        name: 'translate-queue',
      );
      db.isar = database;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final requested = Completer<void>();
      var requests = 0;
      server.listen((request) async {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        requests++;
        if (body['chapter'] == 'Ch 1') {
          request.response.statusCode = 500;
          request.response.write(
            jsonEncode({
              'error': {'code': 'failed'},
            }),
          );
          await request.response.close();
          return;
        }
        request.response.write(
          jsonEncode({
            'blocks': [
              {
                'rect': [.1, .1, .2, .5],
                'text': 'source',
                'translation': 'saved',
              },
            ],
          }),
        );
        await request.response.close();
        if (!requested.isCompleted) requested.complete();
      });
      final runtime = _Runtime();
      final container = ProviderContainer(
        overrides: [
          downloadTranslateSettingProviderGlitch.overrideWith(_Enabled.new),
          downloadTranslateRunnerProviderGlitch.overrideWith((ref) {
            final runner = DownloadTranslateGlitch(ref, runtime: runtime)
              ..start();
            ref.onDispose(runner.dispose);
            return runner;
          }),
        ],
      );
      try {
        await RemoteUpscaleConfigStoreGlitch.write(
          RemoteUpscaleConfigGlitch(url: 'http://127.0.0.1:${server.port}'),
        );
        final manga = Manga.fromJson({
          'id': 7,
          'favorite': true,
          'name': 'Work',
          'source': 'Src',
          'lang': 'ja',
          'status': 0,
          'itemType': 0,
        });
        final chapter = Chapter(id: 3, mangaId: 7, name: 'Ch 1')
          ..manga.value = manga;
        final second = Chapter(id: 4, mangaId: 7, name: 'Ch 2')
          ..manga.value = manga;
        database.writeTxnSync(() {
          database.settings.putSync(Settings(id: 227));
          database.mangas.putSync(manga);
          database.chapters.putSync(chapter);
          chapter.manga.saveSync();
          database.chapters.putSync(second);
          second.manga.saveSync();
        });
        final folder = (await StorageProvider().getMangaMainDirectory(
          chapter,
        ))!;
        await folder.create(recursive: true);
        await File('${folder.path}/Ch 1.cbz').writeAsBytes(
          ZipEncoder().encode(
            Archive()..addFile(ArchiveFile('001.jpg', 3, [1, 2, 3])),
          ),
        );
        await File('${folder.path}/Ch 1.cbz').copy('${folder.path}/Ch 2.cbz');
        final baseline = File(
          '${directory.path}/glitch_translate/downloads_baseline.json',
        );
        await baseline.parent.create(recursive: true);
        await baseline.writeAsString('[]');
        await downloadRepository.enqueue(chapter);
        await downloadRepository.enqueue(second);
        await container.read(downloadTranslateSettingProviderGlitch.future);
        container.read(downloadTranslateRunnerProviderGlitch);
        for (var i = 0; i < 100 && runtime.remaining == 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(
          runtime.remaining,
          1,
          reason: 'reserve translation before images finish',
        );
        final checks = runtime.checks;
        for (var percent = 1; percent <= 10; percent++) {
          await const DownloadStoreGlitch().progress(
            3,
            downloadRepository.getById(3)!.generation,
            percent,
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          runtime.checks - checks,
          lessThan(4),
          reason:
              'progress changes must not repeatedly renew translation runtime',
        );
        await const DownloadStoreGlitch().complete(
          3,
          downloadRepository.getById(3)!.generation,
        );
        await const DownloadStoreGlitch().complete(
          4,
          downloadRepository.getById(4)!.generation,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          runtime.remaining,
          1,
          reason: 'retain lease through the queued handoff',
        );
        await Future<void>.delayed(const Duration(seconds: 4));
        expect(requests, 0);
        readingSessionActiveGlitch = true;
        await container
            .read(pageTranslateOverrideProviderGlitch(7).notifier)
            .set(
              const PageTranslateSettingGlitch(
                enabled: true,
                ocr: 'assistant:nova',
                target: 'ko',
              ),
            );
        await Future<void>.delayed(const Duration(seconds: 4));
        expect(requests, 0);
        readingSessionActiveGlitch = false;
        await requested.future.timeout(const Duration(seconds: 10));
        final markers = Directory(
          '${directory.path}/glitch_translate/chapters-v2',
        );
        for (
          var i = 0;
          i < 100 && (!markers.existsSync() || markers.listSync().isEmpty);
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(markers.listSync(), hasLength(1));
        expect(requests, 2);
        for (var i = 0; i < 100 && runtime.remaining != 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(runtime.remaining, 0);
      } finally {
        container.dispose();
        readingSessionActiveGlitch = false;
        await server.close(force: true);
        await database.close();
        RemoteUpscaleConfigStoreGlitch.reset();
        RemoteUpscaleConfigStoreGlitch.current = oldConfig;
        RemoteUpscaleConfigStoreGlitch.fileProvider = oldConfigFile;
        PageTranslateSettingGlitch.file = oldSettingFile;
        PathProviderPlatform.instance = oldPaths;
        HttpOverrides.global = oldHttp;
        await directory.delete(recursive: true);
      }
    },
  );
}
