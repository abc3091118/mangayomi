import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/glitch/services/isar_size_glitch.dart';

void main() {
  test('64-bit raises the Isar size limit, 32-bit keeps the default', () {
    expect(
      isarMaxSizeMiBGlitch,
      sizeOf<IntPtr>() == 8 ? 8192 : Isar.defaultMaxSizeMiB,
    );
    expect(isarMaxSizeMiBGlitch, greaterThanOrEqualTo(Isar.defaultMaxSizeMiB));
  });

  test('compaction needs a large file, real savings and a loose ratio', () {
    expect(isarCompactConditionGlitch.minFileSize, 128 << 20);
    expect(isarCompactConditionGlitch.minBytes, 64 << 20);
    expect(isarCompactConditionGlitch.minRatio, 1.5);
  });
}
