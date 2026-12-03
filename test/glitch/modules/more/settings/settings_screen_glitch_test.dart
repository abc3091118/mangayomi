import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/glitch/modules/anime/video_enhance_glitch.dart';
import 'package:mangayomi/glitch/modules/anime/video_enhance_tiles_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/model_settings_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/settings_screen_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';

class _SavedVideo extends VideoModeSettingGlitch<VideoUpscaleModeGlitch> {
  _SavedVideo()
    : super(VideoUpscaleModeGlitch.file, VideoUpscaleModeGlitch.choices);

  @override
  Future<VideoUpscaleModeGlitch> build() async => VideoUpscaleModeGlitch.artcnn;
}

void main() {
  for (final language in ['ko', 'en']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'upscale navigation in $language/$brightness at 200 percent',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(320, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final router = GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const GlitchSectionScreenGlitch('upscale'),
              ),
              GoRoute(
                path: '/glitchSection',
                builder: (_, state) =>
                    GlitchSectionScreenGlitch(state.extra! as String),
              ),
              GoRoute(
                path: '/glitchModels',
                builder: (_, _) => const ModelSettingsScreenGlitch(),
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                videoUpscaleModeProviderGlitch.overrideWith(_SavedVideo.new),
                installedUpscaleModelsProviderGlitch.overrideWith(
                  (ref) async => {1},
                ),
              ],
              child: MaterialApp.router(
                routerConfig: router,
                locale: Locale(language),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: appLocalizationsDelegates,
                theme: ThemeData(brightness: brightness),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(2)),
                  child: child!,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text(language == 'ko' ? '만화' : 'Manga'), findsOneWidget);
          expect(find.text(language == 'ko' ? '애니' : 'Anime'), findsOneWidget);
          await tester.tap(
            find.byKey(const ValueKey('glitch-section-upscale-anime')),
          );
          await tester.pumpAndSettle();
          expect(find.byType(VideoUpscaleTilesGlitch), findsOneWidget);
          expect(find.text('ArtCNN'), findsOneWidget);
          expect(find.byType(VideoEnhanceTileGlitch), findsNothing);
          expect(find.byType(ModelSettingsTileGlitch), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('glitch-section-upscale-manga')),
          );
          await tester.pumpAndSettle();
          expect(find.byType(ModelSettingsTileGlitch), findsOneWidget);
          expect(find.byType(VideoUpscaleTilesGlitch), findsNothing);
          await tester.tap(find.byType(ModelSettingsTileGlitch));
          await tester.pumpAndSettle();
          expect(find.byType(ModelSettingsScreenGlitch), findsOneWidget);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          expect(find.byType(ModelSettingsTileGlitch), findsOneWidget);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          expect(find.text(language == 'ko' ? '애니' : 'Anime'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test(
    'player keeps overlay and controls without duplicate enhancement menus',
    () {
      final player = GlitchSectionGlitch.of('player')!.children();
      expect(
        player.whereType<VideoEnhanceTileGlitch>().single.option,
        VideoEnhanceGlitch.overlay,
      );
      expect(player.whereType<VideoEnhanceSectionGlitch>(), isEmpty);
      expect(player.whereType<VideoUpscaleTilesGlitch>(), isEmpty);
      expect(
        GlitchSectionGlitch.all.map((s) => s.id),
        isNot(contains('upscale-anime')),
      );
    },
  );
}
