import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

Future<T?> showMakotoSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  double maxHeightFactor = 0.9,
  bool useRootNavigator = true,
}) => showShioriSheet<T>(
  context,
  title: title,
  maxHeightFactor: maxHeightFactor,
  useRootNavigator: useRootNavigator,
  builder: (sheetContext) => SafeArea(top: false, child: builder(sheetContext)),
);
