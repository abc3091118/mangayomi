import 'package:mangayomi/glitch/services/novel_defaults_glitch.dart';
import 'package:mangayomi/glitch/modules/novel/widgets/novel_tap_zones_glitch.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';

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
import 'package:mangayomi/glitch/modules/novel/novel_chapter_boundary_glitch.dart';
import 'package:mangayomi/modules/novel/novel_reader_view.dart';
import 'package:mangayomi/modules/reader_common/mixins/chapter_controller_mixin.dart';
import 'package:mangayomi/modules/novel/tts/novel_tts_service.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _Controller with ChapterControllerMixin {
  _Controller(this.chapter);
  @override
  final Chapter chapter;
}

class _LShapedDefaults extends NovelDefaultsNotifierGlitch {
  @override
  NovelDefaultsConfigGlitch build() =>
      const NovelDefaultsConfigGlitch(navigationLayout: 1);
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
    'back, reopen and app switching preserve progress in all novel modes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      for (final scenario in [
        (ReaderMode.verticalContinuous, 60, false),
        (ReaderMode.verticalContinuous, 600, false),
        (ReaderMode.ltr, 60, false),
        (ReaderMode.ltr, 60, true),
      ]) {
        chapter.lastPageRead = '0.25';
        db.writeTxnSync(() {
          db.chapters.putSync(
            db.chapters.getSync(chapter.id!)!..lastPageRead = '0.25',
          );
          final settings = db.settings.where().findFirstSync()!;
          settings.personalReaderModeList!.first.readerMode = scenario.$1;
          db.settings.putSync(settings);
        });
        Future<double> jump(dynamic state, double fraction) async {
          if (scenario.$1.isContinuous) {
            final ScrollController scroll = state.scrollController;
            scroll.jumpTo(scroll.position.maxScrollExtent * fraction);
            return fraction;
          }
          expect(state.cachedPagination.pageCount, greaterThan(3));
          final int index = state.cachedPagination.pageForProgress(fraction);
          final pages = find.byType(PageView);
          while (state.currentSpreadIndex != index) {
            final int before = state.currentSpreadIndex;
            final rect = tester.getRect(pages);
            await tester.dragFrom(
              rect.center,
              Offset(index > before ? -rect.width * 0.8 : rect.width * 0.8, 0),
            );
            await tester.pumpAndSettle();
            expect(state.currentSpreadIndex, isNot(before));
          }
          return state.cachedPagination.progressForPage(index) as double;
        }

        double position(dynamic state) {
          if (scenario.$1.isContinuous) {
            final ScrollController scroll = state.scrollController;
            return scroll.offset / scroll.position.maxScrollExtent;
          }
          return state.cachedPagination.progressForPage(
            state.currentSpreadIndex,
          ) as double;
        }

        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              novelDefaultsGlitchProvider.overrideWith(_LShapedDefaults.new),
            ],
            child: MaterialApp(
              navigatorKey: navigator,
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(body: Text('Series')),
            ),
          ),
        );
        Future<void> drain() async {
          var done = false;
          dbWriteQueue
              .run(() {})
              .then((_) => dbWriteQueue.run(() {}))
              .then((_) => done = true);
          for (var attempt = 0; attempt < 2000 && !done; attempt++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump(const Duration(milliseconds: 10));
          }
          expect(done, true);
        }

        final html = List.generate(
          scenario.$2,
          (i) =>
              '<p>Paragraph $i: This is a novel reading progress test with enough text to scroll.</p>',
        ).join();
        Future<dynamic> open({bool loading = false}) async {
          final content = ValueNotifier(html);
          addTearDown(content.dispose);
          navigator.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => ValueListenableBuilder<String>(
                valueListenable: content,
                builder: (_, text, _) => NovelWebView(
                  chapter: chapter,
                  result: loading
                      ? const AsyncLoading()
                      : AsyncData((text, null)),
                ),
              ),
            ),
          );
          await tester.pump();
          if (!loading && scenario.$3) {
            content.value = html.replaceAll(
              'Paragraph',
              'Translated paragraph',
            );
          }
          for (var i = 0; i < 15; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          final dynamic state = tester.state(find.byType(NovelWebView));
          for (var i = 0; !loading && !state.scrolled && i < 100; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump(const Duration(milliseconds: 100));
          }
          await drain();
          expect(tester.takeException(), isNull);
          return state;
        }

        Future<void> close({bool resizeDuringExit = false}) async {
          navigator.currentState!.pop();
          await tester.pump();
          if (resizeDuringExit) {
            tester.view.physicalSize = const Size(390, 844);
            await tester.pump();
          }
          await tester.pump(const Duration(milliseconds: 600));
          await drain();
          expect(tester.takeException(), isNull);
          expect(find.byType(NovelWebView), findsNothing);
        }

        await open(loading: true);
        await close();
        expect(db.chapters.getSync(chapter.id!)!.lastPageRead, '0.25');
        final dynamic first = await open();
        expect(first.scrolled, true);
        if (!scenario.$1.isContinuous) {
          expect(
            first.currentSpreadIndex,
            first.cachedPagination.pageForProgress(0.25),
          );
        }
        if (!scenario.$1.isContinuous) {
          final int before = first.currentSpreadIndex;
          final bounds = tester.getRect(find.byType(NovelTapZonesGlitch));
          await tester.tapAt(
            bounds.topLeft + Offset(bounds.width * .9, bounds.height * .9),
          );
          await tester.pumpAndSettle();
          expect(
            first.currentSpreadIndex,
            before + 1,
            reason: 'L-shaped bottom-right advances the actual reader',
          );
          await tester.tapAt(
            bounds.topLeft + Offset(bounds.width * .1, bounds.height * .1),
          );
          await tester.pumpAndSettle();
          expect(
            first.currentSpreadIndex,
            before,
            reason: 'L-shaped top-left returns to the previous page',
          );
        }
        final savedPosition = await jump(first, 0.65);
        await tester.pump();
        if (!scenario.$1.isContinuous) {
          await tester.tapAt(tester.getRect(find.byType(PageView)).center);
          await tester.pumpAndSettle();
          expect(position(first), closeTo(savedPosition, 0.001));
        }
        if (!scenario.$1.isContinuous) {
          tester.view.physicalSize = const Size(390, 800);
          await tester.pump();
          expect(first.cachedPagination.pageCount, 1);
        }
        navigator.currentState!.pop();
        await tester.pump();
        await drain();
        expect(
          double.parse(db.chapters.getSync(chapter.id!)!.lastPageRead!),
          closeTo(savedPosition, 0.001),
        );
        await tester.pump(const Duration(milliseconds: 600));
        await drain();
        expect(
          double.parse(db.chapters.getSync(chapter.id!)!.lastPageRead!),
          closeTo(savedPosition, 0.001),
        );
        tester.view.physicalSize = const Size(390, 844);
        final dynamic second = await open();
        expect(position(second), closeTo(savedPosition, 0.001));
        if (!scenario.$1.isContinuous) {
          for (final height in [800.0, 780.0]) {
            tester.view.physicalSize = Size(390, height);
            await tester.pump();
            expect(second.scrolled, false);
          }
          for (var i = 0; !second.scrolled && i < 100; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(second.scrolled, true);
          expect(
            second.currentSpreadIndex,
            second.cachedPagination.pageForProgress(savedPosition),
          );
        }
        final backgroundPosition = await jump(second, 0.8);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await drain();
        expect(
          double.parse(db.chapters.getSync(chapter.id!)!.lastPageRead!),
          closeTo(backgroundPosition, 0.001),
        );
        expect(db.historys.where().findFirstSync()!.chapterId, chapter.id);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await close(resizeDuringExit: !scenario.$1.isContinuous);
        expect(
          double.parse(db.chapters.getSync(chapter.id!)!.lastPageRead!),
          closeTo(backgroundPosition, 0.001),
        );
        if (!scenario.$1.isContinuous) {
          final dynamic start = await open();
          await jump(start, 0);
          await close();
          expect(db.chapters.getSync(chapter.id!)!.lastPageRead, '0.0');
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
        await drain();
      }
    },
  );

  testWidgets('TTS stop leaves a long continuous chapter where it was', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final html = List.generate(
      600,
      (i) => '<p>Paragraph $i: enough text to make this chapter scroll.</p>',
    ).join();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NovelWebView(chapter: chapter, result: AsyncData((html, null))),
        ),
      ),
    );
    final dynamic state = tester.state(find.byType(NovelWebView));
    for (var i = 0; !state.scrolled && i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.scrolled, true);
    final ScrollController scroll = state.scrollController;
    scroll.jumpTo(scroll.position.maxScrollExtent / 2);
    await tester.pump();
    final before = scroll.offset;
    expect(before, greaterThan(0));
    NovelTtsService.instance.stop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(scroll.offset, before);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
  });

  test('cached neighbours match the controller at every position', () {
    final manga = db.mangas.getSync(chapter.mangaId!)!;
    db.writeTxnSync(() {
      for (final number in [2, 3]) {
        final next = Chapter(
          mangaId: manga.id,
          name: 'Chapter $number',
          url: '/novel/$number',
        )..manga.value = manga;
        db.chapters.putSync(next);
        next.manga.saveSync();
      }
    });
    for (final current in db.chapters.where().findAllSync()) {
      final controller = _Controller(current);
      final neighbours = NovelNeighboursGlitch();
      final found = neighbours.read(controller);
      expect(
        found.$1?.id,
        controller.hasPreviousChapter ? controller.getPrevChapter().id : null,
      );
      expect(
        found.$2?.id,
        controller.hasNextChapter ? controller.getNextChapter().id : null,
      );
      expect(identical(neighbours.read(controller), found), true);
    }
    expect(
      db.chapters
          .where()
          .findAllSync()
          .map((c) => NovelNeighboursGlitch().read(_Controller(c)))
          .where((n) => n.$1 != null && n.$2 != null),
      hasLength(1),
    );
  });
}
