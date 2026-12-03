// shiori-file: reader gesture settling and boundary transitions use physical page timings

import 'package:flutter/widgets.dart';
import 'package:mangayomi/glitch/modules/reader_common/page_physics_glitch.dart';

export 'package:mangayomi/glitch/modules/reader_common/page_physics_glitch.dart';

class GlitchReaderMotion {
  GlitchReaderMotion._();

  static const Duration pageTurnDuration = Duration(milliseconds: 180);
  static const Curve pageTurnCurve = Curves.easeOutCubic;

  static ScrollPhysics pagePhysics({required bool zoomed}) {
    if (zoomed) return const NeverScrollableScrollPhysics();
    return const GlitchSmoothPagePhysics();
  }
}
