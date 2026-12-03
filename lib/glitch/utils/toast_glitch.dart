import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';

export 'package:mangayomi/eval/model/m_bridge.dart' show botToast;

void toastSaveFailedGlitch(BuildContext context) {
  final ko = context.koGlitch;
  botToast(ko ? '설정을 저장하지 못했습니다.' : 'Could not save settings.', second: 4);
}

Widget toastSpinnerGlitch(BuildContext context) => SizedBox(
  width: 18,
  height: 18,
  child: CircularProgressIndicator(
    strokeWidth: 2,
    color: Theme.of(context).colorScheme.primary,
  ),
);
