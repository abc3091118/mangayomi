import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:material_ui/material_ui.dart';

enum TranslateStageGlitch {
  waiting,
  preparing,
  recognizing,
  translating,
  ready,
  failed,
}

final translateQueueStatusGlitch = ValueNotifier<List<TranslateStageGlitch>>(
  [],
);

TranslateStageGlitch translateStageFromGlitch(String stage) => switch (stage) {
  'translate' => TranslateStageGlitch.translating,
  _ => TranslateStageGlitch.recognizing,
};

// shiori: fixed status colours remain legible on the dark image overlay, independent of the page theme
Color translateStageColorGlitch(TranslateStageGlitch stage) => switch (stage) {
  // shiori: fixed semantic status colour on a dark image scrim
  TranslateStageGlitch.waiting => Colors.amber,
  // shiori: fixed semantic status colour on a dark image scrim
  TranslateStageGlitch.preparing => Colors.amberAccent,
  // shiori: fixed semantic status colour on a dark image scrim
  TranslateStageGlitch.recognizing => Colors.lightBlueAccent,
  // shiori: fixed semantic status colour on a dark image scrim
  TranslateStageGlitch.translating => Colors.purpleAccent,
  // shiori: fixed semantic status colour on a dark image scrim
  TranslateStageGlitch.ready => Colors.greenAccent,
  // shiori: fixed semantic status colour on a dark image scrim
  TranslateStageGlitch.failed => Colors.redAccent,
};

String translateStageLabelGlitch(TranslateStageGlitch stage, bool ko) =>
    switch (stage) {
      TranslateStageGlitch.waiting => ko ? '대기' : 'Waiting',
      TranslateStageGlitch.preparing => ko ? '준비' : 'Preparing',
      TranslateStageGlitch.recognizing => ko ? '글자 인식' : 'Recognizing',
      TranslateStageGlitch.translating => ko ? '번역' : 'Translating',
      TranslateStageGlitch.ready => ko ? '완료' : 'Done',
      TranslateStageGlitch.failed => ko ? '실패' : 'Failed',
    };

class TranslateStageDotGlitch extends StatelessWidget {
  const TranslateStageDotGlitch(this.stage, {super.key});
  final TranslateStageGlitch stage;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 5,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: translateStageColorGlitch(stage),
      ),
    ),
  );
}

class TranslateStatusGlitch extends StatelessWidget {
  const TranslateStatusGlitch({required this.current, super.key});
  final TranslateStageGlitch current;

  @override
  Widget build(BuildContext context) {
    final ko = context.koGlitch;
    return ValueListenableBuilder<List<TranslateStageGlitch>>(
      valueListenable: translateQueueStatusGlitch,
      builder: (context, stages, _) => IgnorePointer(
        child: Semantics(
          label: ko
              ? '번역 ${translateStageLabelGlitch(current, ko)}, 미리 처리 ${stages.length}개 중 ${stages.where((s) => s == TranslateStageGlitch.ready).length}개 완료'
              : 'Translation ${translateStageLabelGlitch(current, ko)}, ${stages.where((s) => s == TranslateStageGlitch.ready).length} of ${stages.length} ahead done',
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
                  TranslateStageDotGlitch(
                    current,
                    key: const ValueKey('translate-current-stage'),
                  ),
                  for (final stage in stages)
                    Padding(
                      padding: const EdgeInsets.only(left: 3),
                      child: TranslateStageDotGlitch(stage),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
