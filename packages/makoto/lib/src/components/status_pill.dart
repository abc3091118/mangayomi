import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

class MakotoStatusPill extends StatelessWidget {
  const MakotoStatusPill({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: ShioriScrim.underText,
        borderRadius: BorderRadius.circular(ShioriShape.cover),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ShioriSpace.s8,
          vertical: ShioriSpace.s4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: ShioriSpace.s8,
          children: children,
        ),
      ),
    ),
  );
}

class MakotoStatusDots extends StatelessWidget {
  const MakotoStatusDots(this.colors, {super.key});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: ShioriSpace.s4,
    children: [for (final color in colors) MakotoStatusDot(color)],
  );
}

class MakotoStatusDot extends StatelessWidget {
  const MakotoStatusDot(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: ShioriSpace.s4,
    child: DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    ),
  );
}
