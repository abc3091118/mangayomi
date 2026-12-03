import 'dart:ffi';

import 'package:isar_community/isar.dart';

final isarMaxSizeMiBGlitch = sizeOf<IntPtr>() == 8
    ? 8192
    : Isar.defaultMaxSizeMiB;

const isarCompactConditionGlitch = CompactCondition(
  minFileSize: 128 << 20,
  minBytes: 64 << 20,
  minRatio: 1.5,
);
