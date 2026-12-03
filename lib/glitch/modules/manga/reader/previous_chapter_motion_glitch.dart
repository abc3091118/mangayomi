import 'package:flutter/widgets.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import 'reader_motion_glitch.dart';

Future<bool> revealPreviousBoundaryGlitch({
  required ScrollController controller,
  required int current,
  required int boundary,
  ListController? list,
  bool reduceMotion = false,
}) async {
  if (!controller.hasClients || (list != null && !list.isAttached)) {
    return false;
  }
  void jump(int index) {
    if (list != null) {
      list.jumpToItem(index: index, scrollController: controller, alignment: 0);
    } else {
      (controller as PageController).jumpToPage(index);
    }
  }

  if (reduceMotion) {
    jump(boundary);
    return true;
  }
  jump(current);
  await WidgetsBinding.instance.endOfFrame;
  if (!controller.hasClients || (list != null && !list.isAttached)) {
    return false;
  }
  jump(boundary);
  final destination = controller.position.pixels;
  jump(current);
  final position = controller.position;
  await controller.animateTo(
    destination,
    duration: GlitchReaderMotion.pageTurnDuration,
    curve: GlitchReaderMotion.pageTurnCurve,
  );
  return controller.hasClients &&
      identical(controller.position, position) &&
      (position.pixels - destination).abs() < 1;
}
