import 'package:flutter/services.dart';
import 'package:mangayomi/glitch/utils/duo_glitch.dart';
import 'package:mangayomi/glitch/utils/duo_reserved_regions_glitch.dart';
import 'package:makoto/makoto.dart';
import 'package:mangayomi/glitch/modules/widgets/system_bars_glitch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/modules/novel/widgets/novel_html_content.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';

class NovelReaderSurfaceGlitch extends ConsumerWidget {
  const NovelReaderSurfaceGlitch({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final background = parseNovelColor(
      ref.watch(novelReaderThemeStateProvider),
      // shiori: reading background when the reader theme stores no colour
      fallback: const Color(0xFF292832),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBarsStyleGlitch(background),
      child: Material(color: background, child: child),
    );
  }
}

class NovelReaderBodyGlitch extends ConsumerWidget {
  const NovelReaderBodyGlitch({
    super.key,
    required this.child,
    required this.progress,
    required this.isUiVisible,
  });

  final Widget child;
  final Widget? progress;
  final bool isUiVisible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!DuoGlitch.current) {
      return Column(
        children: [
          Flexible(child: child),
          ?progress,
        ],
      );
    }
    final size = MediaQuery.sizeOf(context);
    final folded = duoFoldedGlitch(size);
    final readingPadding = ref.watch(novelReaderPaddingStateProvider);
    return ValueListenableBuilder<List<Rect>>(
      valueListenable: DuoReservedRegionsGlitch.regions,
      child: child,
      builder: (context, regions, child) {
        double? cameraBottom;
        for (final region in regions) {
          if (region.right > size.width / 2 &&
              region.left < size.width &&
              region.top < size.height / 2 &&
              region.bottom > 0 &&
              (cameraBottom == null || region.bottom < cameraBottom)) {
            cameraBottom = region.bottom;
          }
        }
        final top = folded
            ? ((cameraBottom ?? MediaQuery.viewPaddingOf(context).top) -
                      readingPadding)
                  .clamp(0.0, size.height)
            : 0.0;
        return Column(
          children: [
            Flexible(
              child: Padding(
                padding: EdgeInsets.only(top: top),
                child: child,
              ),
            ),
            if (progress != null)
              Padding(
                padding: EdgeInsets.only(bottom: folded ? ShioriSpace.s4 : 0),
                child: Visibility(
                  visible: !folded || !isUiVisible,
                  maintainState: true,
                  maintainAnimation: true,
                  maintainSize: true,
                  child: progress!,
                ),
              ),
          ],
        );
      },
    );
  }
}
