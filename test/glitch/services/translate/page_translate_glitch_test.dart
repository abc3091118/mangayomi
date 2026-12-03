import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';

void main() {
  TextLineGlitch line(double x, double y, double w, double h, String t) =>
      TextLineGlitch(Rect.fromLTWH(x, y, w, h), t);

  test('vertical columns merge right to left and join without spaces', () {
    final blocks = groupLinesGlitch([
      line(0.10, 0.10, 0.03, 0.20, 'い'),
      line(0.14, 0.11, 0.03, 0.18, 'あ'),
      line(0.60, 0.50, 0.03, 0.20, 'う'),
    ], lang: 'ja');
    expect(blocks, hasLength(2));
    expect(blocks.first.text, 'あい');
    expect(blocks.first.vertical, isTrue);
    expect(blocks.first.rect.right, closeTo(0.17, 1e-9));
    expect(blocks.first.rect.bottom, closeTo(0.30, 1e-9));
    expect(blocks.last.text, 'う');
  });

  test('horizontal lines merge top to bottom and join with spaces', () {
    final blocks = groupLinesGlitch([
      line(0.10, 0.22, 0.20, 0.04, 'second'),
      line(0.10, 0.17, 0.22, 0.04, 'first'),
      line(0.10, 0.60, 0.20, 0.04, 'far'),
    ], lang: 'en');
    expect(blocks.map((b) => b.text), ['first second', 'far']);
    expect(blocks.first.vertical, isFalse);
  });

  test('lines side by side without overlap stay apart', () {
    final blocks = groupLinesGlitch([
      line(0.10, 0.10, 0.20, 0.04, 'left'),
      line(0.50, 0.10, 0.20, 0.04, 'right'),
    ], lang: 'ko');
    expect(blocks, hasLength(2));
  });

  test('lines sharing a block keep their order and merge with neighbours', () {
    final blocks = groupLinesGlitch([
      TextLineGlitch(
        const Rect.fromLTWH(0.60, 0.10, 0.04, 0.04),
        'こ',
        block: 0,
      ),
      TextLineGlitch(
        const Rect.fromLTWH(0.60, 0.15, 0.04, 0.04),
        'ん',
        block: 0,
      ),
      TextLineGlitch(
        const Rect.fromLTWH(0.60, 0.20, 0.04, 0.04),
        'に',
        block: 0,
      ),
      TextLineGlitch(
        const Rect.fromLTWH(0.55, 0.10, 0.04, 0.04),
        'ち',
        block: 1,
      ),
      TextLineGlitch(
        const Rect.fromLTWH(0.55, 0.15, 0.04, 0.04),
        'は',
        block: 1,
      ),
      TextLineGlitch(
        const Rect.fromLTWH(0.55, 0.20, 0.04, 0.04),
        '！',
        block: 1,
      ),
    ], lang: 'ja');
    expect(blocks, hasLength(1));
    expect(blocks.single.text, 'こんにちは！');
    expect(blocks.single.vertical, isTrue);
  });

  test('vertical lines inside one block read right to left', () {
    final blocks = groupLinesGlitch([
      TextLineGlitch(
        const Rect.fromLTWH(0.50, 0.10, 0.04, 0.30),
        '控えておられる',
        block: 0,
      ),
      TextLineGlitch(
        const Rect.fromLTWH(0.55, 0.10, 0.04, 0.30),
        'もうすぐ婚礼を',
        block: 0,
      ),
      TextLineGlitch(
        const Rect.fromLTWH(0.60, 0.10, 0.04, 0.30),
        'シンシア様は',
        block: 0,
      ),
    ], lang: 'ja');
    expect(blocks.single.text, 'シンシア様はもうすぐ婚礼を控えておられる');
  });

  test('blocks never merge into a page sized box', () {
    final blocks = groupLinesGlitch([
      for (var i = 0; i < 12; i++)
        TextLineGlitch(Rect.fromLTWH(0.95 - i * 0.08, 0.05, 0.05, 0.9), 'x$i'),
    ], lang: 'ja');
    expect(blocks.length, greaterThan(1));
    for (final b in blocks) {
      expect(b.rect.width * b.rect.height, lessThan(0.25));
    }
  });

  test('translated block survives a json round trip', () {
    final block = TranslatedBlockGlitch(
      const Rect.fromLTWH(0.1, 0.2, 0.3, 0.4),
      '原文',
      '원문',
    );
    final copy = TranslatedBlockGlitch.fromJson(block.toJson());
    expect(copy.rect, block.rect);
    expect(copy.source, '原文');
    expect(copy.target, '원문');
  });
}
