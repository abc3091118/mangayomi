import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the Glitch layer builds on Makoto, never on Shiori directly', () {
    final offenders = <String>[];
    for (final entity in Directory('lib/glitch').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.readAsStringSync().contains("package:shiori/")) {
        offenders.add(entity.path);
      }
    }
    expect(offenders, isEmpty);
  });

  test('Shiori itself stays upstream apart from the sheet inset hook', () {
    final touched = <String>[];
    for (final entity in Directory(
      'packages/shiori/lib',
    ).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.readAsStringSync().contains('GLITCH') ||
          entity.path.contains('_glitch')) {
        touched.add(entity.path);
      }
    }
    expect(touched..sort(), [
      'packages/shiori/lib/src/components/sheet.dart',
      'packages/shiori/lib/src/components/sheet_glitch.dart',
    ]);
  });
}
