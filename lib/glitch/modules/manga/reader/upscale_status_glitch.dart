import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:makoto/makoto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'upscale_options_glitch.dart';

import 'package:mangayomi/glitch/services/upscale/upscale_engine_glitch.dart'
    show UpscaleStageGlitch;

final upscaleQueueStatusGlitch = ValueNotifier<List<UpscaleStageGlitch>>([]);

Color upscaleStageColorGlitch(UpscaleStageGlitch stage) => switch (stage) {
  UpscaleStageGlitch.waiting =>
    Colors.white38, // shiori: status on the image scrim
  UpscaleStageGlitch.processing =>
    Colors.lightBlueAccent, // shiori: status on the image scrim
  UpscaleStageGlitch.ready =>
    Colors.greenAccent, // shiori: status on the image scrim
  UpscaleStageGlitch.failed =>
    Colors.redAccent, // shiori: status on the image scrim
};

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
        return MakotoStatusPill(
          children: [
            if (current != null)
              Semantics(
                label: switch (current) {
                  UpscaleStageGlitch.processing => ko ? '처리 중' : 'Processing',
                  UpscaleStageGlitch.ready => ko ? '완료' : 'Completed',
                  UpscaleStageGlitch.failed => ko ? '실패' : 'Failed',
                  UpscaleStageGlitch.waiting => ko ? '대기 중' : 'Waiting',
                },
                child: MakotoStatusDot(
                  upscaleStageColorGlitch(current),
                  key: const ValueKey('upscale-current-stage'),
                ),
              ),
            if (dots)
              Semantics(
                label: ko
                    ? '업스케일 ${stages.length}개 중 ${stages.where((s) => s == UpscaleStageGlitch.ready).length}개 완료'
                    : '${stages.where((s) => s == UpscaleStageGlitch.ready).length} of ${stages.length} upscaled',
                child: MakotoStatusDots([
                  for (final stage in stages) upscaleStageColorGlitch(stage),
                ]),
              ),
            if (showLabel)
              Text(
                label,
                style: context.shiori.text.badge.copyWith(color: Colors.white),
              ),
          ],
        );
      },
    );
  }
}
