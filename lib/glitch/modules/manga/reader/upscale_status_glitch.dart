import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'upscale_options_glitch.dart';

import 'package:mangayomi/glitch/services/upscale/upscale_engine_glitch.dart'
    show UpscaleStageGlitch;

final upscaleQueueStatusGlitch = ValueNotifier<List<UpscaleStageGlitch>>([]);

// shiori: fixed status colours remain legible on the dark image overlay, independent of the page theme
Color upscaleStageColorGlitch(UpscaleStageGlitch stage) => switch (stage) {
  // shiori: fixed semantic status colour on a dark image scrim
  UpscaleStageGlitch.waiting => Colors.white38,
  // shiori: fixed semantic status colour on a dark image scrim
  UpscaleStageGlitch.processing => Colors.lightBlueAccent,
  // shiori: fixed semantic status colour on a dark image scrim
  UpscaleStageGlitch.ready => Colors.greenAccent,
  // shiori: fixed semantic status colour on a dark image scrim
  UpscaleStageGlitch.failed => Colors.redAccent,
};

class UpscaleStageDotGlitch extends StatelessWidget {
  const UpscaleStageDotGlitch(this.stage, {super.key});
  final UpscaleStageGlitch stage;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 5,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: upscaleStageColorGlitch(stage),
      ),
    ),
  );
}

class UpscaleStatusGlitch extends ConsumerWidget {
  const UpscaleStatusGlitch({
    required this.label,
    this.downloaded = false,
    this.stage,
    super.key,
  });
  final String label;
  final bool downloaded;

  final UpscaleStageGlitch? stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    bool enabled(UpscaleOptionGlitch option) =>
        ref.watch(upscaleOptionProviderGlitch(option)).asData?.value ??
        option.defaultValue;
    final showLabel = enabled(
      downloaded
          ? UpscaleOptionGlitch.downloadLabel
          : UpscaleOptionGlitch.label,
    );
    final showQueue = !downloaded && enabled(UpscaleOptionGlitch.queue);
    if (!showLabel && !showQueue) return const SizedBox.shrink();
    final ko = context.koGlitch;
    return ValueListenableBuilder<List<UpscaleStageGlitch>>(
      valueListenable: upscaleQueueStatusGlitch,
      builder: (context, stages, _) {
        final dots = showQueue && stages.isNotEmpty;
        final current = showQueue ? stage : null;
        if (!showLabel && !dots && current == null) {
          return const SizedBox.shrink();
        }
        return IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              // shiori: image-overlay scrim, independent of the app surface colour
              color: Colors.black54,
              // shiori: compact reader HUD footprint, kept off the artwork
              borderRadius: BorderRadius.circular(6),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (current != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Semantics(
                        label: switch (current) {
                          UpscaleStageGlitch.processing =>
                            ko ? '처리 중' : 'Processing',
                          UpscaleStageGlitch.ready => ko ? '완료' : 'Completed',
                          UpscaleStageGlitch.failed => ko ? '실패' : 'Failed',
                          UpscaleStageGlitch.waiting => ko ? '대기 중' : 'Waiting',
                        },
                        child: UpscaleStageDotGlitch(
                          current,
                          key: const ValueKey('upscale-current-stage'),
                        ),
                      ),
                    ),
                  if (dots)
                    Semantics(
                      label: ko
                          ? '업스케일 ${stages.length}개 중 ${stages.where((s) => s == UpscaleStageGlitch.ready).length}개 완료'
                          : '${stages.where((s) => s == UpscaleStageGlitch.ready).length} of ${stages.length} upscaled',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < stages.length; i++)
                            Padding(
                              padding: EdgeInsets.only(left: i == 0 ? 0 : 3),
                              child: UpscaleStageDotGlitch(stages[i]),
                            ),
                        ],
                      ),
                    ),
                  if (dots && showLabel) const SizedBox(width: 6),
                  if (showLabel)
                    Text(
                      label,
                      // shiori: white compact text on the fixed dark image scrim
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
