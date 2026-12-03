import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/manga/detail/manga_detail_main.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shiori/shiori.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _TranslationSetting extends PageTranslateNotifierGlitch {
  @override
  Future<PageTranslateSettingGlitch> build() async =>
      const PageTranslateSettingGlitch();
}

void main() {
  late Directory dir;
  late Isar db;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
    dir = await Directory.systemTemp.createTemp('mangayomi-detail-glitch-');
    db = await StorageProvider().initDB(dir.path);
    app.isar = db;
  });

  tearDownAll(() async {
    await db.close(deleteFromDisk: true);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets(
    'novel overflow opens Shiori translation settings saved for this series',
    (tester) async {
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Paths(dir.path);
      final novel = Manga.fromJson({
        'name': 'Novel series',
        'genre': <String>[],
        'author': '',
        'artist': '',
        'description': '',
        'favorite': true,
        'isLocalArchive': false,
        'status': 0,
        'itemType': 2,
        'source': 'Demo',
        'lang': 'ja',
        'link': '/novel',
      });
      await tester.runAsync(
        () => db.writeTxn(() async {
          await db.mangas.put(novel);
        }),
      );
      final container = ProviderContainer(
        overrides: [
          pageTranslateProviderGlitch.overrideWith(_TranslationSetting.new),
        ],
      );
      addTearDown(() {
        container.dispose();
        PathProviderPlatform.instance = paths;
      });
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MangaReaderDetail(mangaId: novel.id!),
          ),
        ),
      );
      Future<void> tick() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }

      for (var i = 0; i < 15; i++) {
        await tick();
      }
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Translation settings'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 15; i++) {
        await tick();
      }
      expect(find.byType(ShioriSwitchRow), findsOneWidget);
      expect(find.text('Source language'), findsOneWidget);
      expect(find.text('Translation language'), findsOneWidget);
      await tester.tap(find.text('Assistant translation'));
      final enabledBy = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(enabledBy) &&
          container
                  .read(pageTranslateOverrideProviderGlitch(novel.id!))
                  .asData
                  ?.value
                  ?.enabled !=
              true) {
        await tick();
      }
      expect(
        container
            .read(pageTranslateOverrideProviderGlitch(novel.id!))
            .requireValue!
            .enabled,
        isTrue,
      );
      expect(
        container.read(pageTranslateProviderGlitch).requireValue.enabled,
        isFalse,
      );
      await tester.tap(find.text('Translation language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Korean').hitTestable());
      await tester.pumpAndSettle();
      final targetBy = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(targetBy) &&
          container
                  .read(pageTranslateOverrideProviderGlitch(novel.id!))
                  .asData
                  ?.value
                  ?.target !=
              'ko') {
        await tick();
      }
      final reopened = ProviderContainer(
        overrides: [
          pageTranslateProviderGlitch.overrideWith(_TranslationSetting.new),
        ],
      );
      try {
        final saved = await tester.runAsync(
          () => reopened.read(
            pageTranslateOverrideProviderGlitch(novel.id!).future,
          ),
        );
        expect(saved!.enabled, isTrue);
        expect(saved.useAssistant, isTrue);
        expect(saved.target, 'ko');
      } finally {
        reopened.dispose();
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
