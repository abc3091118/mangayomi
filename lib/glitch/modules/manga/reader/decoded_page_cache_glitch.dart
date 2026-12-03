import 'dart:ui' as ui;

import '../../../../modules/manga/reader/u_chap_data_preload.dart';

Future<void> withReaderImageGlitch(
  ui.Image image,
  Future<void> Function() use,
) async {
  try {
    await use();
  } finally {
    image.dispose();
  }
}

void releaseDecodedPageGlitch(UChapDataPreload? page) {
  if (page == null) return;
  page.decodedImage?.dispose();
  page.decodedImage = null;
}

void releaseArchiveBytesGlitch(UChapDataPreload page) =>
    page.chapterUrlModel?.archiveImages.clear();
