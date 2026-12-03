import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makoto/makoto.dart';
import 'package:material_ui/material_ui.dart';

ThemeData _theme() => buildMakotoTheme(
  brightness: Brightness.dark,
  colors: FlexColor.schemesList[2].dark,
  tintSurfaces: false,
  blendLevel: 10,
  density: ShioriDensity.phone,
);

void main() {
  testWidgets('the Makoto theme carries Shiori and its own tokens', (
    tester,
  ) async {
    MakotoTokens? tokens;
    ShioriTokens? shiori;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Builder(
          builder: (context) {
            tokens = context.makoto;
            shiori = context.shiori;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(tokens, MakotoTokens.base);
    expect(shiori, isNotNull);
    expect(tokens!.columnCenter, 48);
  });

  testWidgets('the status column backs the pill and shows the back button', (
    tester,
  ) async {
    final visible = ValueNotifier(false);
    var popped = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Stack(
          children: [
            MakotoStatusColumn(
              visible: visible,
              backTop: 160,
              canPop: true,
              onBack: () => popped++,
              backingKey: const ValueKey('backing'),
              backButtonKey: const ValueKey('back'),
            ),
          ],
        ),
      ),
    );
    expect(find.byKey(const ValueKey('back')), findsNothing);
    visible.value = true;
    await tester.pumpAndSettle();
    final backing = tester.getRect(find.byKey(const ValueKey('backing')));
    expect(backing.top, kToolbarHeight);
    expect(backing.bottom, 160 - ShioriSpace.s16);
    expect(tester.getTopLeft(find.byKey(const ValueKey('back'))).dy, 160);
    await tester.tap(find.byKey(const ValueKey('back')));
    expect(popped, 1);
  });

  testWidgets('the capsule marks the selected item', (tester) async {
    var tapped = -1;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Center(
          child: MakotoTabCapsule(
            selectedIndex: 1,
            items: [
              for (var i = 0; i < 2; i++)
                MakotoCapsuleItem(
                  icon: const Icon(Symbols.home_rounded),
                  selectedIcon: const Icon(Symbols.home_rounded, fill: 1),
                  tooltip: 'item $i',
                  onPressed: () => tapped = i,
                ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(IconButton), findsNWidgets(2));
    await tester.tap(find.byTooltip('item 0'));
    expect(tapped, 0);
  });

  testWidgets('the Makoto sheet keeps its body above the system bar only', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 120, bottom: 144);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showMakotoSheet<void>(
              context,
              title: 'Sheet',
              builder: (_) => const SizedBox(key: ValueKey('body'), height: 20),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final sheet = tester.getRect(find.byType(ShioriSheet));
    final body = tester.getRect(find.byKey(const ValueKey('body')));
    expect(sheet.bottom - body.bottom, 48);
    expect(tester.getRect(find.text('Sheet')).top - sheet.top, lessThan(40));
  });
}
