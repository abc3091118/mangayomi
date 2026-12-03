import 'package:bot_toast/bot_toast.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/reader_common/novel_translation_cache_tile_glitch.dart';
import 'package:mangayomi/glitch/providers/novel_translation_queue_glitch.dart';
import 'package:mangayomi/glitch/repositories/novel_translation_store_glitch.dart';

class _Queue extends NovelTranslationQueueGlitch {
  final calls = <int?>[];
  @override
  Future<List<NovelTranslationJobGlitch>> build() async => [];
  @override
  Future<void> clearCache({int? mangaId}) async => calls.add(mangaId);
}

void main() {
  for (final mangaId in <int?>[null, 2]) {
    testWidgets(
      'cache reset confirms ${mangaId == null ? 'all series' : 'one series'} and supports cancel',
      (tester) async {
        final queue = _Queue();
        final container = ProviderContainer(
          overrides: [
            novelTranslationQueueProviderGlitch.overrideWith(() => queue),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              builder: BotToastInit(),
              home: Scaffold(
                body: NovelTranslationCacheTileGlitch(mangaId: mangaId),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Reset translation cache'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            mangaId == null
                ? 'Deletes cached novel translations for all series'
                : 'Deletes cached novel translations for this series',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(queue.calls, isEmpty);
        await tester.tap(find.text('Reset translation cache'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reset'));
        await tester.pumpAndSettle();
        expect(queue.calls, [mangaId]);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
