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

  test('Shiori itself stays upstream, no exceptions', () {
    final touched = <String>[];
    for (final entity in Directory(
      'packages/shiori',
    ).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.readAsStringSync().contains('GLITCH') ||
          entity.path.contains('_glitch')) {
        touched.add(entity.path);
      }
    }
    expect(touched, isEmpty);
  });

  test('the Makoto choice sheet is the Shiori one over the Makoto sheet', () {
    String code(String path) => File(path)
        .readAsLinesSync()
        .where(
          (l) => !l.startsWith('import ') && !l.trimLeft().startsWith('//'),
        )
        .join()
        .replaceAll(RegExp(r'\s'), '');
    final shiori = code('packages/shiori/lib/src/components/choice.dart')
        .replaceAll('showShiori', 'showMakoto');
    expect(
      code('packages/makoto/lib/src/components/choice.dart'),
      shiori.substring(shiori.indexOf('Future<T?>showMakotoChoice')),
    );
  });

  test('choice sheets go through Makoto, which keeps the bottom inset', () {
    final call = RegExp(r'\bshowShiori(?:Multi)?Choice\b');
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (call.hasMatch(entity.readAsStringSync())) offenders.add(entity.path);
    }
    expect(offenders, isEmpty);
  });

  test('every IconButton in the Glitch layer and Makoto has a tooltip', () {
    final call = RegExp(r'\bIconButton(?:\.(?!styleFrom\b)\w+)?\(');
    final offenders = <String>[];
    for (final root in ['lib/glitch', 'packages/makoto/lib']) {
      for (final entity in Directory(root).listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = entity.readAsStringSync();
        for (final match in call.allMatches(source)) {
          if (_arguments(source, match.end).contains('tooltip:')) continue;
          final line = '\n'.allMatches(source.substring(0, match.start)).length;
          offenders.add('${entity.path}:${line + 1}');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}

String _arguments(String source, int start) {
  var depth = 1;
  var i = start;
  while (depth > 0 && i < source.length) {
    final c = source[i];
    if (c == '(') depth++;
    if (c == ')') depth--;
    i++;
  }
  return source.substring(start, i);
}
