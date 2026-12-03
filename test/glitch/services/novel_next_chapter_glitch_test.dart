import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/glitch/modules/novel/novel_chapter_boundary_glitch.dart';
import 'package:mangayomi/glitch/providers/novel_epub_glitch.dart';
import 'package:mangayomi/services/get_html_content.dart';
import 'package:mangayomi/modules/novel/widgets/novel_html_content.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/glitch/modules/novel/utils/novel_prepared_chapter_glitch.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/src/rust/api/epub.dart';

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/novel/novel_reader_view.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  late Directory directory;
  late Isar db;
  late Chapter chapter;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final previous = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      await Isar.initializeIsarCore(download: true);
    } finally {
      HttpOverrides.global = previous;
    }
  });
  setUp(() async {
    directory = Directory.systemTemp.createTempSync('novel-reader-lifecycle-');
    db = await StorageProvider().initDB(directory.path);
    app.isar = db;
    final manga = Manga(
      source: 'source',
      author: '',
      artist: '',
      genre: [],
      imageUrl: '',
      lang: 'ko',
      link: '/novel',
      name: 'Novel',
      status: Status.ongoing,
      description: '',
      sourceId: 1,
      itemType: ItemType.novel,
    );
    db.writeTxnSync(() {
      db.mangas.putSync(manga);
      chapter = Chapter(
        mangaId: manga.id,
        name: 'Chapter',
        url: '/novel/1',
        lastPageRead: '0.25',
      )..manga.value = manga;
      db.chapters.putSync(chapter);
      chapter.manga.saveSync();
      db.settings.putSync(
        Settings(fullScreenReader: false, keepScreenOnReader: false)
          ..personalReaderModeList = [
            PersonalReaderMode()
              ..mangaId = manga.id
              ..readerMode = ReaderMode.verticalContinuous,
          ]
          ..sortChapterList = []
          ..chapterFilterDownloadedList = []
          ..chapterFilterUnreadList = []
          ..chapterFilterBookmarkedList = []
          ..filterScanlatorList = [],
      );
    });
    final previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(directory.path);
    addTearDown(() => PathProviderPlatform.instance = previousPaths);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in ['window_manager', 'flutter_tts']) {
      messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => false,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(MethodChannel(name), null),
      );
    }
    messenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage([null]),
    );
  });
  tearDown(() async {
    await db.close(deleteFromDisk: true);
    directory.deleteSync(recursive: true);
  });

  testWidgets(
    'adjacent chapters are prepared and backward entry restores the last page',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late Chapter next, previous;
      db.writeTxnSync(() {
        chapter.name = 'Chapter 2';
        db.chapters.putSync(chapter);
        next = Chapter(
          mangaId: chapter.mangaId,
          name: 'Chapter 3',
          url: '/novel/3',
        )..manga.value = chapter.manga.value;
        db.chapters.putSync(next);
        next.manga.saveSync();
        previous = Chapter(
          mangaId: chapter.mangaId,
          name: 'Chapter 1',
          url: '/novel/1',
        )..manga.value = chapter.manga.value;
        db.chapters.putSync(previous);
        previous.manga.saveSync();
        final settings = db.settings.where().findFirstSync()!;
        settings.personalReaderModeList!.first.readerMode = ReaderMode.ltr;
        db.settings.putSync(settings);
      });
      final html = List.generate(
        30,
        (i) => '<p>Next chapter paragraph $i ${'words ' * 12}</p>',
      ).join();
      final loads = <int, int>{};
      final container = ProviderContainer(
        overrides: [
          getHtmlContentProvider.overrideWith((ref, requested) async {
            loads.update(requested.id!, (n) => n + 1, ifAbsent: () => 1);
            return (html, null as EpubNovel?);
          }),
        ],
      );
      final lease = container.listen(
        novelPreparedChapterProviderGlitch,
        (_, _) {},
      );
      addTearDown(() {
        lease.close();
        container.dispose();
      });
      final fullscreenChanges = <bool>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('window_manager'), (
            call,
          ) async {
            if (call.method == 'setFullScreen') {
              fullscreenChanges.add(call.arguments['isFullScreen'] as bool);
            }
            return false;
          });
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: navigator,
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: NovelWebView(
              chapter: chapter,
              result: AsyncData((html, null)),
            ),
          ),
        ),
      );
      final prepared = container.read(novelPreparedChapterProviderGlitch);
      Object? keyFor(int id) => prepared.paginations.keys
          .where((key) => (key as (int?, String, Object)).$1 == id)
          .firstOrNull;
      for (
        var i = 0;
        i < 500 && (keyFor(next.id!) == null || keyFor(previous.id!) == null);
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(tester.takeException(), isNull);
      expect(loads[next.id], 1);
      expect(loads[previous.id], 1);
      expect(prepared.paginations.length, 2);
      expect(db.chapters.getSync(previous.id!)!.lastPageRead, '');
      final pages = prepared.pagesFor(keyFor(next.id!)!);
      expect(pages, isNotNull);
      expect(pages!.pageCount, greaterThan(1));
      expect(db.chapters.getSync(next.id!)!.lastPageRead, '');
      for (
        var i = 0;
        i < 500 && db.historys.where().findFirstSync() == null;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(db.historys.where().findFirstSync()?.chapterId, chapter.id);
      final dynamic current = tester.state(find.byType(NovelWebView));
      current.spreadController.jumpToPage(current.cachedPagination.pageCount);
      await tester.pump();
      final background = parseNovelColor(
        container.read(novelReaderThemeStateProvider),
        fallback: const Color(0xff292832),
      );
      expect(
        tester
            .widgetList<Container>(
              find.descendant(
                of: find.byType(NovelScrollProgressBanner),
                matching: find.byType(Container),
              ),
            )
            .map((widget) => widget.color),
        contains(background),
      );

      bool? direction;
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => NovelChapterBoundaryPageGlitch(
            leading: true,
            chapter: chapter,
            previous: previous,
            next: next,
            mangaName: 'Novel',
            readerMode: ReaderMode.ltr,
            onProceed: (value) => direction = value,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.widgetWithText(ShioriButton, 'Previous chapter'));
      expect(direction, false);
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      navigator.currentState!.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => NovelReaderView(chapterId: next.id!),
        ),
      );
      await tester.pump();
      await tester.pump();
      dynamic state = tester.state(find.byType(NovelWebView).last);
      expect(state.cachedPagination, same(pages));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(loads[next.id], 1);
      await tester.pump(const Duration(seconds: 1));
      expect(
        fullscreenChanges,
        isEmpty,
        reason: 'Replacing a chapter must not restore the app window',
      );
      navigator.currentState!.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => NovelReaderView(chapterId: chapter.id!),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final dynamic middle = tester.state(find.byType(NovelWebView).last);
      for (
        var i = 0;
        i < 500 && (!middle.scrolled || keyFor(previous.id!) == null);
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      final previousPages = prepared.pagesFor(keyFor(previous.id!)!);
      NovelChapterBoundaryGlitch.openAtBoundary(previous, next: false);
      navigator.currentState!.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => NovelReaderView(chapterId: previous.id!),
        ),
      );
      await tester.pump();
      await tester.pump();
      state = tester.state(find.byType(NovelWebView).last);
      expect(state.cachedPagination, same(previousPages));
      expect(state.currentSpreadIndex, previousPages!.pageCount - 1);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      container.read(novelFontSizeStateProvider.notifier).set(24);
      await tester.pump();
      expect(state.cachedPagination, isNot(same(previousPages)));
      for (var i = 0; i < 300 && !state.scrolled; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(state.scrolled, true);
      expect(prepared.paginations.length, lessThanOrEqualTo(2));
      await tester.pumpWidget(const SizedBox());
      expect(fullscreenChanges, [false]);
      lease.close();
      container.dispose();
      await tester.pump(const Duration(seconds: 3));
      var drained = false;
      dbWriteQueue
          .run(() {})
          .then((_) => dbWriteQueue.run(() {}))
          .then((_) => drained = true);
      for (var i = 0; i < 200 && !drained; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(drained, true);
      expect(tester.takeException(), isNull);
    },
  );
  test('adjacent EPUB chapters share the parsed book and images', () async {
    const book = EpubNovel(
      name: 'Book',
      chapters: [
        EpubChapter(name: 'First', content: '<p>first</p>', path: 'first'),
        EpubChapter(name: 'Next', content: '<p>next</p>', path: 'next'),
      ],
      images: [],
      stylesheets: [],
    );
    var parses = 0;
    final container = ProviderContainer(
      overrides: [
        novelEpubProviderGlitch('book.epub').overrideWith((ref) async {
          parses++;
          return book;
        }),
      ],
    );
    addTearDown(container.dispose);
    chapter
      ..archivePath = 'book.epub'
      ..url = 'first';
    final next = Chapter(
      mangaId: chapter.mangaId,
      name: 'Next',
      url: 'next',
      archivePath: 'book.epub',
    )..manga.value = chapter.manga.value;
    final firstProvider = getHtmlContentProvider(chapter: chapter);
    final nextProvider = getHtmlContentProvider(chapter: next);
    container.listen(firstProvider, (_, _) {});
    container.listen(nextProvider, (_, _) {});
    final first = await container.read(firstProvider.future);
    final second = await container.read(nextProvider.future);
    expect(first.$1, contains('<p>first</p>'));
    expect(second.$1, contains('<p>next</p>'));
    expect(first.$2, same(second.$2));
    expect(parses, 1);
  });
}
