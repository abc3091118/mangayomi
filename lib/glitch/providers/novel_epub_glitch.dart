import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/src/rust/api/epub.dart';

final novelEpubProviderGlitch = FutureProvider.autoDispose
    .family<EpubNovel, String>(
      (ref, path) => parseEpubFromPath(epubPath: path, fullData: true),
    );
