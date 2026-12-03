import 'package:makoto/makoto.dart';
import 'package:material_ui/material_ui.dart';

List<Widget> pageHeaderGlitch(BuildContext context, String title) => [
  SizedBox(height: MediaQuery.paddingOf(context).top),
  MakotoPageHeader(title: title),
];
