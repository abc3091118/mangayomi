import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/reader_common/page_translate_settings_glitch.dart';
import 'package:mangayomi/glitch/services/translate/device_ocr_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/glitch/services/live_sync/app_settings_glitch.dart';
import 'package:mangayomi/glitch/services/live_sync/settings_glitch.dart';

class _Setting extends PageTranslateNotifierGlitch {
  @override
  Future<PageTranslateSettingGlitch> build() async =>
      const PageTranslateSettingGlitch(enabled: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final novel in [false, true]) {
    testWidgets('${novel ? 'novel' : 'manga'} sheet rows follow one order', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [pageTranslateProviderGlitch.overrideWith(_Setting.new)],
          child: MaterialApp(
            home: Scaffold(body: PageTranslateTilesGlitch(novel: novel)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final titles = [
        novel ? 'Translation' : 'Overlay translation',
        if (!novel && deviceOcrPlatformGlitch) ...[
          'Text recognition',
          'Model settings',
        ],
        if (!novel && !deviceOcrPlatformGlitch) 'Glitch Assistant',
        'Translator',
        'AI API',
        'Source language',
        'Translation language',
      ];
      final tops = [
        for (final title in titles)
          tester.getTopLeft(find.text(title).first).dy,
      ];
      expect(tops, [...tops]..sort(), reason: titles.join(' > '));
      expect(
        find.byType(ShioriSettingRow),
        findsNWidgets(
          titles.length - find.byType(ShioriSwitchRow).evaluate().length,
        ),
      );
    });
  }
  test('legacy Nova migration, explicit off and automatic languages survive saving', () async {
    final dir = Directory.systemTemp.createTempSync('translate-setting');
    final previous = PageTranslateSettingGlitch.file;
    final file = File('${dir.path}/setting');
    PageTranslateSettingGlitch.file = () async => file;
    addTearDown(() {
      PageTranslateSettingGlitch.file = previous;
      dir.deleteSync(recursive: true);
    });
    await file.writeAsString(
      jsonEncode({'enabled': true, 'ocr': 'assistant:nova', 'target': 'ko'}),
    );
    final value = await PageTranslateSettingGlitch.read();
    expect(value.useAssistant, isTrue);
    expect(value.source, isNull);
    await value.save();
    expect((await PageTranslateSettingGlitch.read()).toJson(), value.toJson());
    await file.writeAsString(
      jsonEncode({
        ...value.toJson(),
        'assistant': false,
        'ocr': 'assistant:nova',
      }),
    );
    expect((await PageTranslateSettingGlitch.read()).useAssistant, isFalse);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(pageTranslateProviderGlitch.future);
    PageTranslateSettingGlitch.file = () async =>
        File('${file.path}/unwritable');
    await expectLater(
      container.read(pageTranslateProviderGlitch.notifier).set(value),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      container.read(pageTranslateProviderGlitch).requireValue.useAssistant,
      isFalse,
    );
  });
  test('sync accepts only the four setting fields and never page content', () {
    expect(liveSyncSettingKeysGlitch, contains('page_translate'));
    final value = const PageTranslateSettingGlitch(
      enabled: true,
      ocr: 'assistant:nova',
    ).toJson();
    expect(validLiveSyncSettingGlitch('page_translate', value), isTrue);
    for (final key in value.keys) {
      final malformed = {...value}..remove(key);
      expect(validLiveSyncSettingGlitch('page_translate', malformed), isFalse);
      malformed[key] = 42;
      expect(validLiveSyncSettingGlitch('page_translate', malformed), isFalse);
    }
    expect(
      validLiveSyncSettingGlitch('page_translate', {
        ...value,
        'image': 'private',
      }),
      isFalse,
    );
    expect(
      validLiveSyncSettingGlitch('page_translate', {
        ...value,
        'target': 'invalid',
      }),
      isFalse,
    );
  });
}
