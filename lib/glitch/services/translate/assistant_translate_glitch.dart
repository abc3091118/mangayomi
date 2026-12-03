import 'dart:convert';
import 'dart:io';

import 'package:mangayomi/glitch/services/isolate_service_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_client_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_ocr_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';

Future<List<String>> assistantTranslateMangaGlitch(
  String url,
  String token,
  List<String> texts, {
  required String source,
  required String target,
  String? series,
  String? chapter,
  int? page,
  String? pageHash,
  List<TextBlockGlitch>? blocks,
  Duration timeout = const Duration(minutes: 3),
  GlitchRequestCancellation? cancellation,
}) => _assistantTranslateGlitch(
  url,
  token,
  texts,
  source: source,
  target: target,
  series: series,
  chapter: chapter,
  page: page,
  pageHash: pageHash,
  blocks: blocks,
  timeout: timeout,
  cancellation: cancellation,
);

Future<List<String>> assistantTranslateNovelGlitch(
  String url,
  String token,
  List<String> texts, {
  required String source,
  required String target,
  String? series,
  String? chapter,
  GlitchRequestCancellation? cancellation,
}) => _assistantTranslateGlitch(
  url,
  token,
  texts,
  source: source,
  target: target,
  series: series,
  chapter: chapter,
  novel: true,
  timeout: const Duration(minutes: 11),
  cancellation: cancellation,
);

bool assistantNovelTooLargeGlitch(List<String> texts) =>
    texts.length > 16384 ||
    texts.fold<int>(0, (n, text) => n + utf8.encode(text).length) > 1024 * 1024;

Future<List<String>> _assistantTranslateGlitch(
  String url,
  String token,
  List<String> texts, {
  required String source,
  required String target,
  String? series,
  String? chapter,
  int? page,
  String? pageHash,
  List<TextBlockGlitch>? blocks,
  bool novel = false,
  required Duration timeout,
  GlitchRequestCancellation? cancellation,
}) async {
  final translated = <String>[];
  if (novel && assistantNovelTooLargeGlitch(texts)) {
    throw const HttpException('too_large');
  }
  var start = 0;
  while (start < texts.length) {
    var end = start;
    var bytes = 0;
    while (end < texts.length && end - start < (novel ? texts.length : 64)) {
      final length = utf8.encode(texts[end]).length;
      if (length > 256 * 1024) throw const HttpException('too_large');
      if (!novel && bytes + length > 256 * 1024) break;
      bytes += length;
      end++;
    }
    final batch = texts.sublist(start, end);
    final dynamic body = await assistantPostGlitch(
      url,
      token,
      novel ? 'v1/translate/novel/chapter' : 'v1/translate/manga',
      {
        'texts': batch,
        'source': source,
        'target': target,
        if (series != null && series.isNotEmpty)
          'series': assistantNameGlitch(series),
        if (chapter != null && chapter.isNotEmpty)
          'chapter': assistantNameGlitch(chapter),
        'page': ?page,
        if (pageHash != null &&
            pageHash.isNotEmpty &&
            start == 0 &&
            end == texts.length)
          'page_hash': pageHash,
        if (blocks != null &&
            blocks.length == texts.length &&
            start == 0 &&
            end == texts.length)
          'blocks': [
            for (final b in blocks)
              {
                'rect': [
                  for (final v in [
                    b.rect.left,
                    b.rect.top,
                    b.rect.width,
                    b.rect.height,
                  ])
                    (v * 1e6).round() / 1e6,
                ],
                'plain': b.plain,
              },
          ],
      },
      timeout: timeout,
      cancellation: cancellation,
      maxBytes: (novel ? 16 : 4) * 1024 * 1024,
    );
    final dynamic out = body is Map ? body['texts'] : null;
    if (out is! List ||
        out.length != batch.length ||
        out.any((t) => t is! String || t.length > 16384)) {
      throw const HttpException('bad_response');
    }
    translated.addAll(out.cast<String>());
    start = end;
  }
  return translated;
}
