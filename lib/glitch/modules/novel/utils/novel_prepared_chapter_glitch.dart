import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/modules/novel/utils/novel_paginator.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
import 'package:mangayomi/services/get_html_content.dart';
import 'package:mangayomi/src/rust/api/epub.dart';

final novelChapterContentProviderGlitch = FutureProvider.autoDispose
    .family<(String, EpubNovel?), int>((ref, id) async {
      final result = await ref.watch(
        getHtmlContentProvider(chapter: chapterRepository.getById(id)).future,
      );
      if (!ref.mounted) return result;
      final keep = ref.keepAlive();
      final expiry = Timer(const Duration(seconds: 2), keep.close);
      ref.onDispose(expiry.cancel);
      return result;
    });

final novelPreparedChapterProviderGlitch = Provider.autoDispose((ref) {
  return NovelPreparedChapterGlitch();
});

class NovelPreparedChapterGlitch {
  final paginations = <Object, NovelPaginationResult>{};
  final _translations = <Object, String>{};

  NovelPaginationResult? pagesFor(Object key) => paginations[key];
  String? translationFor(Object key) => _translations[key];

  void savePages(Object key, NovelPaginationResult result) {
    paginations.remove(key);
    paginations[key] = result;
    while (paginations.length > 2) {
      paginations.remove(paginations.keys.first);
    }
  }

  void saveTranslation(Object key, String html) {
    _translations.remove(key);
    _translations[key] = html;
    while (_translations.length > 2) {
      _translations.remove(_translations.keys.first);
    }
  }

  void clearTranslation() {
    _translations.clear();
    paginations.clear();
  }
}
