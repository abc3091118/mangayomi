import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

import 'tokens.dart';

ThemeData buildMakotoTheme({
  required Brightness brightness,
  required FlexSchemeColor colors,
  required bool tintSurfaces,
  required int blendLevel,
  required ShioriDensity density,
  bool pureBlack = false,
  String? fontFamily,
  MakotoTokens tokens = MakotoTokens.base,
}) {
  final theme = buildShioriTheme(
    brightness: brightness,
    colors: colors,
    tintSurfaces: tintSurfaces,
    blendLevel: blendLevel,
    density: density,
    pureBlack: pureBlack,
    fontFamily: fontFamily,
  );
  return theme.copyWith(extensions: [...theme.extensions.values, tokens]);
}
