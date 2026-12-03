import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

class MakotoTokens extends ThemeExtension<MakotoTokens> {
  const MakotoTokens({
    this.columnCenter = ShioriSpace.s48,
    this.statusBand = 112,
    this.foldedBackTop = 160,
    this.bandExtra = ShioriSpace.s12,
    this.contentWidth = 640,
  });

  static const base = MakotoTokens();

  final double columnCenter;
  final double statusBand;
  final double foldedBackTop;
  final double bandExtra;
  final double contentWidth;

  @override
  MakotoTokens copyWith({
    double? columnCenter,
    double? statusBand,
    double? foldedBackTop,
    double? bandExtra,
    double? contentWidth,
  }) => MakotoTokens(
    columnCenter: columnCenter ?? this.columnCenter,
    statusBand: statusBand ?? this.statusBand,
    foldedBackTop: foldedBackTop ?? this.foldedBackTop,
    bandExtra: bandExtra ?? this.bandExtra,
    contentWidth: contentWidth ?? this.contentWidth,
  );

  @override
  MakotoTokens lerp(covariant MakotoTokens? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension MakotoContext on BuildContext {
  MakotoTokens get makoto =>
      Theme.of(this).extension<MakotoTokens>() ?? MakotoTokens.base;
}
