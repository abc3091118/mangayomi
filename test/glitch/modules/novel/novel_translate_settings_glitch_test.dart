import 'package:shiori/shiori.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/reader_common/page_translate_settings_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';

class _Setting extends PageTranslateNotifierGlitch {
  @override
  Future<PageTranslateSettingGlitch> build() async =>
      const PageTranslateSettingGlitch(enabled: true);
  @override
  Future<void> set(PageTranslateSettingGlitch value) async =>
      state = AsyncData(value);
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
    expect(find.text('Assistant translation'), findsOneWidget);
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
}
