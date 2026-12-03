import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

Widget _host(double bottomInset) => MaterialApp(
  theme: buildShioriTheme(
    brightness: Brightness.dark,
    colors: FlexColor.schemesList[2].dark,
    tintSurfaces: false,
    blendLevel: 10,
    density: ShioriDensity.phone,
  ),
  home: MediaQuery(
    data: MediaQueryData(
      padding: EdgeInsets.only(top: 40, bottom: bottomInset),
    ),
    child: const Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: ShioriSheet(
          title: 'Sheet',
          child: SizedBox(key: ValueKey('body'), height: 20),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('the body stays above the system navigation bar only', (
    tester,
  ) async {
    await tester.pumpWidget(_host(48));
    final sheet = tester.getRect(find.byType(ShioriSheet));
    final body = tester.getRect(find.byKey(const ValueKey('body')));
    expect(sheet.bottom - body.bottom, 48);
    expect(
      tester.getRect(find.text('Sheet')).top - sheet.top,
      lessThan(40),
      reason: 'the top inset is not applied inside a sheet',
    );
    await tester.pumpWidget(_host(0));
    final flat = tester.getRect(find.byType(ShioriSheet));
    expect(
      flat.bottom - tester.getRect(find.byKey(const ValueKey('body'))).bottom,
      0,
    );
  });
}
