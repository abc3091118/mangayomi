import 'package:mangayomi/glitch/providers/always_show_bars_glitch.dart';
import 'package:mangayomi/glitch/utils/duo_glitch.dart';
import 'package:mangayomi/utils/system_ui.dart';

void updateNovelMenuSystemUiGlitch({
  required bool fullScreenReader,
  required bool continuous,
  required bool menuVisible,
}) {
  if (!DuoGlitch.current && (!fullScreenReader || !continuous)) return;
  if (menuVisible) {
    restoreSystemUI();
  } else {
    hideSystemBarsGlitch(SystemBarsSurfaceGlitch.novel);
  }
}
