import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/services/isolate_service_glitch.dart';
import 'package:mangayomi/glitch/services/translate/device_ocr_glitch.dart';

import 'device_ocr_fake_glitch.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('naflex target sizes match the Nova reference', () {
    expect(naflexTargetGlitch(40, 300), (th: 96, tw: 672, nh: 6, nw: 42));
    expect(naflexTargetGlitch(300, 40), (th: 672, tw: 96, nh: 42, nw: 6));
    expect(naflexTargetGlitch(100, 100), (th: 256, tw: 256, nh: 16, nw: 16));
    expect(naflexTargetGlitch(20, 600), (th: 48, tw: 1360, nh: 3, nw: 85));
    expect(naflexTargetGlitch(16, 16), (th: 128, tw: 128, nh: 8, nw: 8));
  });

  test('prefill inputs reproduce the reference index tables and masks', () {
    const nh = 3, nw = 5;
    final rgb = Uint8List(nw * 16 * nh * 16 * 3);
    final grid = Float32List(256 * 768);
    final inputs = prefillInputsGlitch((rgb, nh, nw, grid));
    final unshuffle = inputs['unshuffle_idx'] as Int32List;
    expect(unshuffle.sublist(0, 12), [0, 1, 5, 6, 2, 3, 7, 8, 4, 4, 9, 9]);
    final dw9 = inputs['dw_idx9'] as Int32List;
    expect(dw9.sublist(0, 18), [
      0,
      0,
      1,
      0,
      0,
      1,
      3,
      3,
      4,
      0,
      1,
      2,
      0,
      1,
      2,
      3,
      4,
      5,
    ]);
    final cf = inputs['cf_mask'] as Float32List;
    const l = deviceOcrVisTokensGlitch;
    int zeros(int head) => cf
        .sublist(head * l * l, (head + 1) * l * l)
        .where((v) => v == 0)
        .length;
    expect(
      [for (var h = 0; h < 8; h++) zeros(h)],
      [753, 753, 753, 753, 748, 748, 748, 748],
    );
    List<int> row(int head, int q) => [
      for (var k = 0; k < l; k++)
        if (cf[(head * l + q) * l + k] == 0) k,
    ];
    expect(row(0, 1), [0, 1]);
    expect(row(4, 1), [1, 2, 5]);
    expect(row(0, 100), [0, 1, 2, 3, 4, 5]);
    final decMask = inputs['dec_vis_mask'] as Float32List;
    expect(decMask.where((v) => v == 0).length, 6);
    expect((inputs['bos_mask'] as Float32List).where((v) => v == 0).length, 7);
    expect(
      (inputs['vis_attn_mask'] as Float32List).where((v) => v == 0).length,
      15,
    );
    final cos = inputs['cos_vis'] as Float32List;
    expect(cos.sublist(32, 36), [1.0, 1.0, 1.0, 1.0]);
    expect(cos[32 + 16], closeTo(0.5403, 1e-4));
    expect(cos[32 + 17], closeTo(0.8460, 1e-4));
    expect((inputs['pixel_values'] as Float32List).length, 256 * 768);
    expect((inputs['pixel_values'] as Float32List)[0], -1);
  });

  test('db post-process expands and rescales text regions', () {
    const w = 64, h = 64;
    final prob = Float32List(w * h);
    for (var y = 10; y < 20; y++) {
      for (var x = 8; x < 40; x++) {
        prob[y * w + x] = 0.9;
      }
    }
    for (var y = 40; y < 41; y++) {
      for (var x = 50; x < 60; x++) {
        prob[y * w + x] = 0.9;
      }
    }
    final boxes = dbBoxesGlitch((prob, w, h, 128, 128));
    expect(boxes, hasLength(1));
    final box = boxes.single;
    expect(box[0], lessThan(8 * 2));
    expect(box[1], lessThan(10 * 2));
    expect(box[2], greaterThan(40 * 2));
    expect(box[3], greaterThan(20 * 2));
    expect(box[2], lessThan(64 * 2));
  });

  test(
    'vertical columns group right to left and horizontal lines top down',
    () {
      final blocks = groupOcrLinesGlitch(
        [
          ([100.0, 10.0, 120.0, 200.0], 'col1'),
          ([76.0, 12.0, 96.0, 198.0], 'col2'),
          ([400.0, 400.0, 600.0, 420.0], 'row1'),
          ([402.0, 424.0, 598.0, 444.0], 'row2'),
          ([700.0, 700.0, 720.0, 710.0], '   '),
        ],
        1000,
        1000,
      );
      expect(blocks, hasLength(2));
      expect(blocks[0].vertical, isTrue);
      expect(blocks[0].text, 'col1\ncol2');
      expect(blocks[0].rect.left, closeTo(0.076, 1e-6));
      expect(blocks[1].vertical, isFalse);
      expect(blocks[1].text, 'row1\nrow2');
    },
  );

  test('byte-level tokens decode to text and skip special ids', () {
    final vocab = List<String>.filled(16003, '');
    vocab[10] = 'ã';
    vocab[11] = 'ģ';
    vocab[12] = 'Ĥ';
    vocab[13] = 'Ġhi';
    final bundle = DeviceOcrBundleGlitch('', vocab, Float32List(0), {
      'bos': 16001,
      'eos': 16002,
      'pad': 16000,
      'text_rope_offset': 64.0,
    });
    expect(decodeTokensGlitch(bundle, [2, 10, 11, 12, 13, 16002]), 'あ hi');
    expect(jsonEncode(decodeTokensGlitch(bundle, [16001, 3])), '""');
  });

  test(
    'pages are recognized one at a time and a cancelled wait never starts',
    () async {
      final fake = await DeviceOcrFakeGlitch.install();
      addTearDown(fake.uninstall);
      fake.gates['p0.png'] = Completer<void>();
      final first = deviceRecognizePageGlitch('${fake.root.path}/p0.png');
      final cancellation = GlitchRequestCancellation();
      final second = deviceRecognizePageGlitch(
        '${fake.root.path}/p1.png',
        cancellation: cancellation,
      );
      final third = deviceRecognizePageGlitch('${fake.root.path}/p2.png');
      for (var i = 0; i < 500 && fake.detected.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(fake.detected, ['p0.png']);
      cancellation.cancel();
      fake.gates['p0.png']!.complete();
      expect((await first).single.text, 'p0');
      await expectLater(second, throwsA(isA<GlitchRequestCancelled>()));
      expect((await third).single.text, 'p2');
      expect(fake.detected, ['p0.png', 'p2.png']);
      expect(fake.interleaved, 0);
    },
  );
}
