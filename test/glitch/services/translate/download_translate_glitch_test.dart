import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/providers/download_translate_setting_glitch.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/services/isolate_service_glitch.dart';
import 'package:mangayomi/glitch/services/translate/download_translate_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/services/downloaded_chapter.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _Disabled extends DownloadTranslateSettingNotifierGlitch {
  @override
  Future<bool> build() async => false;
}

void main() {
  test('desktop keeps translating when hidden; mobile requires foreground', () {
    for (final state in [null, ...AppLifecycleState.values]) {
      expect(downloadTranslationForegroundGlitch(state, mobile: false), isTrue);
      expect(
        downloadTranslationForegroundGlitch(state, mobile: true),
        state == null || state == AppLifecycleState.resumed,
      );
    }
  });
  late Directory directory;
  late Chapter chapter;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('download-translate');
    File('${directory.path}/001.jpg').writeAsBytesSync([1]);
    File('${directory.path}/002.png').writeAsBytesSync([2]);
    final manga = Manga(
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
      itemType: ItemType.manga,
    )..id = 7;
    chapter = Chapter(id: 3, mangaId: 7, name: 'Ch 1')..manga.value = manga;
  });
  tearDown(() => directory.delete(recursive: true));
  List<File> pages(int count) => [
    for (var i = 1; i <= count; i++)
      File('${directory.path}/00$i.${i == 2 ? 'png' : 'jpg'}'),
  ];

  test('downloaded folder pages translate in order with reader keys', () async {
    final calls = <(String, String, String, String?, String?, int?)>[];
    await translateDownloadedChapterGlitch(
      chapter: chapter,
      downloaded: DownloadedChapter.fromPages(directory, pageFiles: pages(2)),
      setting: const PageTranslateSettingGlitch(
        enabled: true,
        ocr: 'assistant:nova',
      ),
      locale: const Locale('ko'),
      archivePages: (_) async => throw StateError('no archive'),
      translate:
          (
            path, {
            required source,
            required target,
            ocr = PageTranslateSettingGlitch.ocrPlatform,
            series,
            chapter,
            page,
            cancellation,
          }) async {
            calls.add((path, source, target, series, chapter, page));
            if (page == 1) throw const HttpException('no_text_regions');
            return null;
          },
    );
    expect(calls, [
      ('${directory.path}/001.jpg', 'ja', 'ko', 'Src/Work', 'Ch 1', 0),
      ('${directory.path}/002.png', 'ja', 'ko', 'Src/Work', 'Ch 1', 1),
    ]);
  });

  test('notes the assistant kept aside are keyed by the final page bytes and '
      'pages without one fall back', () async {
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(directory.path);
    addTearDown(() => PathProviderPlatform.instance = previous);
    const block = TranslatedBlockGlitch(
      Rect.fromLTWH(0.1, 0.2, 0.3, 0.4),
      'おい',
      'おい!',
      plain: false,
    );
    await writeDeferredTranslationGlitch(
      3,
      [
        [block],
        null,
      ],
      source: 'ja',
      target: 'ko',
      ocr: 'assistant:nova',
      assistant: ' http://a ',
    );
    Future<List<List<TranslatedBlockGlitch>?>?> read(String target) =>
        readDeferredTranslationGlitch(
          3,
          source: 'ja',
          target: target,
          ocr: 'assistant:nova',
          assistant: 'http://a',
        );
    expect(await read('en'), isNull);
    final kept = (await read('ko'))!;
    final fallback = <int?>[];
    await translateDownloadedChapterGlitch(
      chapter: chapter,
      downloaded: DownloadedChapter.fromPages(directory, pageFiles: pages(2)),
      setting: const PageTranslateSettingGlitch(
        enabled: true,
        ocr: 'assistant:nova',
      ),
      locale: const Locale('ko'),
      archivePages: (_) async => throw StateError('no archive'),
      translate: deferredTranslatePageGlitch(
        kept,
        assistant: 'http://a',
        fallback:
            (
              path, {
              required source,
              required target,
              ocr = PageTranslateSettingGlitch.ocrPlatform,
              series,
              chapter,
              page,
              cancellation,
            }) async {
              fallback.add(page);
              return null;
            },
      ),
    );
    expect(fallback, [1]);
    final digest = await sha256
        .bind(File('${directory.path}/001.jpg').openRead())
        .first;
    final key = sha256.convert(
      utf8.encode(
        jsonEncode([
          'page-v2',
          '$digest',
          'ja',
          'ko',
          'assistant:nova',
          jsonEncode(['http://a', 'Src/Work']),
        ]),
      ),
    );
    final stored = jsonDecode(
      File('${directory.path}/glitch_translate/$key.json').readAsStringSync(),
    ) as List;
    expect(stored.single, containsPair('t', 'おい!'));
    await deleteDeferredTranslationGlitch(3);
    expect(await read('ko'), isNull);
  });

  test(
    'missing pages fail instead of marking a partial chapter complete',
    () async {
      var calls = 0;
      await expectLater(
        translateDownloadedChapterGlitch(
          chapter: chapter,
          downloaded: DownloadedChapter.fromPages(
            directory,
            pageFiles: pages(3),
          ),
          setting: const PageTranslateSettingGlitch(enabled: true),
          locale: const Locale('ko'),
          archivePages: (_) async => throw StateError('no archive'),
          translate:
              (
                path, {
                required source,
                required target,
                ocr = PageTranslateSettingGlitch.ocrPlatform,
                series,
                chapter,
                page,
                cancellation,
              }) async {
                calls++;
                return null;
              },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(calls, 2);
    },
  );
  test('runtime expiry stops before reading the next page', () async {
    var calls = 0;
    await expectLater(
      translateDownloadedChapterGlitch(
        chapter: chapter,
        downloaded: DownloadedChapter.fromPages(directory, pageFiles: pages(2)),
        setting: const PageTranslateSettingGlitch(enabled: true),
        locale: const Locale('ko'),
        archivePages: zipPagesGlitch,
        allowed: () async => calls == 0,
        translate:
            (
              path, {
              required source,
              required target,
              ocr = PageTranslateSettingGlitch.ocrPlatform,
              series,
              chapter,
              page,
              cancellation,
            }) async {
              calls++;
              return null;
            },
      ),
      throwsA(isA<GlitchRequestCancelled>()),
    );
    expect(calls, 1);
    expect(File('${directory.path}/002.png').existsSync(), isTrue);
  });
  test('same language skips, other errors and cancellation stop', () async {
    var calls = 0;
    Future<Object?> translate(
      String path, {
      required String source,
      required String target,
      String ocr = PageTranslateSettingGlitch.ocrPlatform,
      String? series,
      String? chapter,
      int? page,
      GlitchRequestCancellation? cancellation,
    }) async {
      calls++;
      throw const HttpException('assistant_not_configured');
    }

    final downloaded = DownloadedChapter.fromPages(
      directory,
      pageFiles: pages(2),
    );
    await translateDownloadedChapterGlitch(
      chapter: chapter,
      downloaded: downloaded,
      setting: const PageTranslateSettingGlitch(enabled: true, target: 'ja'),
      locale: const Locale('ko'),
      archivePages: (_) async =>
          (pages: <Uint8List? Function()>[], close: () async {}),
      translate: translate,
    );
    expect(calls, 0);
    await expectLater(
      translateDownloadedChapterGlitch(
        chapter: chapter,
        downloaded: downloaded,
        setting: const PageTranslateSettingGlitch(enabled: true),
        locale: const Locale('ko'),
        archivePages: (_) async =>
            (pages: <Uint8List? Function()>[], close: () async {}),
        translate: translate,
      ),
      throwsA(isA<HttpException>()),
    );
    expect(calls, 1);
    await expectLater(
      translateDownloadedChapterGlitch(
        chapter: chapter,
        downloaded: downloaded,
        setting: const PageTranslateSettingGlitch(enabled: true),
        locale: const Locale('ko'),
        archivePages: (_) async =>
            (pages: <Uint8List? Function()>[], close: () async {}),
        translate: translate,
        cancellation: GlitchRequestCancellation()..cancel(),
      ),
      throwsA(isA<GlitchRequestCancelled>()),
    );
    expect(calls, 1);
  });
  test(
    'baseline excludes old downloads without treating chapter IDs as a clock',
    () async {
      final file = File('${directory.path}/baseline.json');
      final initial = await downloadTranslationBaselineGlitch(file, {
        1000,
        1500,
      });
      expect(initial, {1000, 1500});
      expect(initial.contains(500), isFalse);
      final afterRestart = await downloadTranslationBaselineGlitch(file, {
        500,
        1000,
        1500,
        2000,
      });
      expect(afterRestart, initial);
      expect(afterRestart.contains(500), isFalse);
      await file.writeAsString('corrupt');
      await expectLater(
        downloadTranslationBaselineGlitch(file, {}),
        throwsFormatException,
      );
      expect(await file.readAsString(), 'corrupt');
    },
  );

  test('overlapping starts retain the first completed snapshot', () async {
    final file = File('${directory.path}/concurrent-baseline.json');
    final snapshots = await Future.wait([
      downloadTranslationBaselineGlitch(file, {1000}),
      downloadTranslationBaselineGlitch(file, {500, 1000}),
    ]);
    expect(snapshots, [
      {1000},
      {1000},
    ]);
    expect(await downloadTranslationBaselineGlitch(file, {}), {1000});
  });

  test('disabled runner never opens the download database', () async {
    final container = ProviderContainer(
      overrides: [
        downloadTranslateSettingProviderGlitch.overrideWith(_Disabled.new),
      ],
    );
    addTearDown(container.dispose);
    await container.read(downloadTranslateSettingProviderGlitch.future);
    expect(container.read(downloadTranslateRunnerProviderGlitch), isNull);
  });

  for (final outcome in ['success', 'failure', 'cancel', 'read failure']) {
    test('CBZ input closes after $outcome', () async {
      final file = File('${directory.path}/chapter.cbz');
      await file.writeAsBytes(
        ZipEncoder().encode(
          Archive()..addFile(ArchiveFile('001.jpg', 3, [1, 2, 3])),
        ),
      );
      var closed = false;
      String? translatedPath;
      final cancellation = GlitchRequestCancellation();
      final work = translateDownloadedChapterGlitch(
        chapter: chapter,
        downloaded: DownloadedChapter.fromArchive(file),
        setting: const PageTranslateSettingGlitch(enabled: true),
        locale: const Locale('ko'),
        cancellation: cancellation,
        archivePages: (path) async {
          final opened = await zipPagesGlitch(path);
          if (outcome == 'cancel') cancellation.cancel();
          return (
            pages: outcome == 'read failure'
                ? <Uint8List? Function()>[
                    () => throw const FormatException('bad page'),
                  ]
                : opened.pages,
            close: () async {
              await opened.close();
              closed = true;
            },
          );
        },
        translate:
            (
              path, {
              required source,
              required target,
              ocr = PageTranslateSettingGlitch.ocrPlatform,
              series,
              chapter,
              page,
              cancellation,
            }) async {
              translatedPath = path;
              expect(path, contains('glitch_download_translate_'));
              if (outcome == 'failure') throw const HttpException('failed');
              return null;
            },
      );
      if (outcome == 'success') {
        await work;
      } else {
        await expectLater(work, throwsA(anything));
      }
      expect(closed, isTrue);
      if (translatedPath != null) {
        expect(File(translatedPath!).parent.existsSync(), isFalse);
      }
    });
  }
}
