import 'package:mangayomi/glitch/services/file_setting_glitch.dart';
import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';
import 'package:mangayomi/glitch/repositories/title_settings_files_glitch.dart';
export 'package:mangayomi/glitch/repositories/title_settings_files_glitch.dart'
    show pageTranslateOverridesDirGlitch;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:mangayomi/glitch/services/isolate_service_glitch.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/services/translate/assistant_ocr_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/upscale_glitch.dart'
    show titleReaderSettingsChangedGlitch;
import 'package:path_provider/path_provider.dart';

const _channel = MethodChannel('glitch/page_translate');

bool get pageTranslatePlatformGlitch =>
    Platform.isIOS || Platform.isMacOS || Platform.isAndroid;

Future<bool> pageTranslateSupportedGlitch() async {
  if (!pageTranslatePlatformGlitch) return false;
  try {
    final supported = await _channel.invokeMethod<bool>('supported') ?? false;
    debugPrint('[GlitchTranslate] supported=$supported');
    return supported;
  } on MissingPluginException {
    debugPrint('[GlitchTranslate] channel missing');
    return false;
  }
}

class TextLineGlitch {
  const TextLineGlitch(this.rect, this.text, {this.block});
  final Rect rect;
  final String text;
  final int? block;
}

class TextBlockGlitch {
  const TextBlockGlitch(
    this.rect,
    this.text,
    this.vertical, {
    this.plain = true,
    this.translation,
  });
  final Rect rect;
  final String text;
  final bool vertical;
  final bool plain;
  final String? translation;
}

class TranslatedBlockGlitch {
  const TranslatedBlockGlitch(
    this.rect,
    this.source,
    this.target, {
    this.plain = true,
  });
  final Rect rect;
  final String source;
  final String target;
  final bool plain;

  Map<String, dynamic> toJson() => {
    'r': [rect.left, rect.top, rect.width, rect.height],
    's': source,
    't': target,
    'p': plain,
  };
  factory TranslatedBlockGlitch.fromJson(Map<String, dynamic> json) {
    final r = (json['r'] as List).cast<num>();
    return TranslatedBlockGlitch(
      Rect.fromLTWH(
        r[0].toDouble(),
        r[1].toDouble(),
        r[2].toDouble(),
        r[3].toDouble(),
      ),
      json['s'] as String,
      json['t'] as String,
      plain: json['p'] != false,
    );
  }
}

Future<void> prepareTranslateGlitch(String source, String target) => _channel
    .invokeMethod<void>('prepare', {'source': source, 'target': target});

Future<List<TextLineGlitch>> recognizePageGlitch(
  String path,
  String source,
) async {
  final raw = await _channel.invokeMethod<List<Object?>>('recognize', {
    'source': path,
    'lang': source,
  });
  return [
    for (final item in raw ?? const [])
      if (item is Map)
        TextLineGlitch(
          Rect.fromLTWH(
            (item['x'] as num).toDouble(),
            (item['y'] as num).toDouble(),
            (item['w'] as num).toDouble(),
            (item['h'] as num).toDouble(),
          ),
          item['text'] as String,
          block: item['b'] as int?,
        ),
  ];
}

Future<List<String>> translateTextsGlitch(
  List<String> texts,
  String source,
  String target,
) async {
  final raw = await _channel.invokeMethod<List<Object?>>('translate', {
    'texts': texts,
    'source': source,
    'target': target,
  });
  return (raw ?? const []).cast<String>();
}

List<TextBlockGlitch> groupLinesGlitch(
  List<TextLineGlitch> lines, {
  required String lang,
}) {
  final units = <({Rect rect, List<TextLineGlitch> lines})>[];
  final byBlock = <int, int>{};
  for (final line in lines) {
    final index = line.block == null ? null : byBlock[line.block!];
    if (index == null) {
      if (line.block != null) byBlock[line.block!] = units.length;
      units.add((rect: line.rect, lines: [line]));
    } else {
      final unit = units[index];
      units[index] = (
        rect: unit.rect.expandToInclude(line.rect),
        lines: unit.lines..add(line),
      );
    }
  }
  bool vertical(Rect r) => r.height > r.width * 1.5;
  bool near(Rect ra, Rect rb) {
    if (vertical(ra) != vertical(rb)) return false;
    final w = ra.width < rb.width ? ra.width : rb.width;
    final h = ra.height < rb.height ? ra.height : rb.height;
    if (vertical(ra)) {
      final overlap =
          (ra.bottom.clamp(rb.top, rb.bottom) - ra.top.clamp(rb.top, rb.bottom))
              .abs();
      final gap = ra.left > rb.left ? ra.left - rb.right : rb.left - ra.right;
      return overlap >= h * 0.3 && gap <= w * 0.8;
    }
    final overlap =
        (ra.right.clamp(rb.left, rb.right) - ra.left.clamp(rb.left, rb.right))
            .abs();
    final gap = ra.top > rb.top ? ra.top - rb.bottom : rb.top - ra.bottom;
    return overlap >= w * 0.3 && gap <= h * 0.8;
  }

  final groups = [
    for (final unit in units) [unit],
  ];
  final bounds = [for (final unit in units) unit.rect];
  var i = 0;
  while (i < groups.length) {
    var merged = false;
    for (var j = i + 1; j < groups.length; j++) {
      final union = bounds[i].expandToInclude(bounds[j]);
      if (union.width * union.height <= 0.12 &&
          groups[i].any((a) => groups[j].any((b) => near(a.rect, b.rect)))) {
        groups[i].addAll(groups.removeAt(j));
        bounds[i] = union;
        bounds.removeAt(j);
        merged = true;
        break;
      }
    }
    if (!merged) i++;
  }
  final joiner = lang.startsWith('ja') || lang.startsWith('zh') ? '' : ' ';
  int readingOrder(bool isVertical, Rect a, Rect b) {
    if (isVertical) {
      final column = b.center.dx - a.center.dx;
      if (column.abs() > (a.width < b.width ? a.width : b.width) * 0.5) {
        return column.sign.toInt();
      }
      return a.top.compareTo(b.top);
    }
    final row = a.center.dy - b.center.dy;
    if (row.abs() > (a.height < b.height ? a.height : b.height) * 0.5) {
      return row.sign.toInt();
    }
    return a.left.compareTo(b.left);
  }

  return [
    for (var g = 0; g < groups.length; g++)
      () {
        final group = groups[g];
        final rect = bounds[g];
        final isVertical = vertical(rect);
        final all = [for (final unit in group) ...unit.lines]
          ..sort((a, b) => readingOrder(isVertical, a.rect, b.rect));
        return TextBlockGlitch(
          rect,
          [for (final line in all) line.text.trim()].join(joiner),
          isVertical,
        );
      }(),
  ];
}

class PageTranslateSettingGlitch {
  const PageTranslateSettingGlitch({
    this.enabled = false,
    this.source,
    this.target,
    this.ocr = ocrPlatform,
  });
  final bool enabled;
  final String? source;
  final String? target;
  final String ocr;

  static const ocrPlatform = 'platform';
  bool get useAssistant => isAssistant(ocr);

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'assistant': useAssistant,
    'source': source,
    'target': target,
  };

  factory PageTranslateSettingGlitch.fromJson(
    Map<String, dynamic> json,
  ) => PageTranslateSettingGlitch(
    enabled: json['enabled'] == true,
    source: sources.contains(json['source']) ? json['source'] as String : null,
    target: targets.contains(json['target']) ? json['target'] as String : null,
    ocr:
        (json['assistant'] is bool
            ? json['assistant'] == true
            : json['ocr'] is String && isAssistant(json['ocr'] as String))
        ? assistant('nova')
        : ocrPlatform,
  );

  static bool isAssistant(String ocr) => ocr.startsWith('assistant:');
  static String assistant(String engine) => 'assistant:$engine';

  static const sources = ['ja', 'ko', 'zh', 'en'];

  static const targets = [
    'ko',
    'en',
    'ja',
    'zh',
    'es',
    'fr',
    'de',
    'pt',
    'ru',
    'id',
    'vi',
    'th',
    'ar',
  ];

  String resolvedTarget(Locale locale) => target ?? locale.languageCode;

  String resolvedSource(String? mangaLang) =>
      source ?? (sources.contains(mangaLang) ? mangaLang! : 'ja');

  PageTranslateSettingGlitch copyWith({
    bool? enabled,
    String? source,
    String? target,
    String? ocr,
  }) => PageTranslateSettingGlitch(
    enabled: enabled ?? this.enabled,
    source: source ?? this.source,
    target: target ?? this.target,
    ocr: ocr ?? this.ocr,
  );

  static Future<File> Function() file = () async => File(
    '${(await getApplicationSupportDirectory()).path}/glitch_page_translate',
  );

  static Future<PageTranslateSettingGlitch> read() async {
    try {
      final json = jsonDecode(
        await (await file()).readAsString(),
      ) as Map<String, dynamic>;
      return PageTranslateSettingGlitch.fromJson(json);
    } catch (_) {
      return const PageTranslateSettingGlitch();
    }
  }

  Future<void> save() async {
    await writeJsonFileGlitch(await file(), {...toJson(), 'ocr': ocr});
  }
}

final pageTranslateSupportedProviderGlitch = FutureProvider<bool>(
  (ref) => pageTranslateSupportedGlitch(),
);

final pageTranslateProviderGlitch =
    AsyncNotifierProvider<
      PageTranslateNotifierGlitch,
      PageTranslateSettingGlitch
    >(PageTranslateNotifierGlitch.new);

class PageTranslateNotifierGlitch
    extends AsyncNotifier<PageTranslateSettingGlitch>
    with SerialWritesGlitch<PageTranslateSettingGlitch> {
  @override
  Future<PageTranslateSettingGlitch> build() =>
      PageTranslateSettingGlitch.read();

  Future<void> set(PageTranslateSettingGlitch value) => writeGlitch(() async {
    await value.save();
    return value;
  });
}

final pageTranslateOverrideProviderGlitch =
    AsyncNotifierProvider.family<
      PageTranslateOverrideGlitch,
      PageTranslateSettingGlitch?,
      int
    >(PageTranslateOverrideGlitch.new);

class PageTranslateOverrideGlitch
    extends AsyncNotifier<PageTranslateSettingGlitch?> {
  PageTranslateOverrideGlitch(this.mangaId);
  final int mangaId;
  Future<File> _file() async => File(
    '${(await getApplicationSupportDirectory()).path}/$pageTranslateOverridesDirGlitch/$mangaId',
  );

  @override
  Future<PageTranslateSettingGlitch?> build() async {
    final file = await _file();
    if (!await file.exists()) return null;
    try {
      final value = jsonDecode(await file.readAsString());
      return value is Map<String, dynamic>
          ? PageTranslateSettingGlitch.fromJson(value)
          : null;
    } on FormatException {
      return null;
    } on FileSystemException catch (error) {
      if (error.osError?.errorCode == 2) return null;
      rethrow;
    }
  }

  Future<void> set(PageTranslateSettingGlitch? value) {
    return pageTranslateWritesGlitch.run(() async {
      await future;
      await writeJsonFileGlitch(await _file(), value?.toJson());
      if (ref.mounted) state = AsyncData(value);
      titleReaderSettingsChangedGlitch.value++;
    });
  }

  static Future<void> delete(int mangaId) =>
      deleteTitleSettingFileGlitch(pageTranslateOverridesDirGlitch, mangaId);

  static Future<void> resetAll() => pageTranslateWritesGlitch.run(() async {
    final dir = Directory(
      '${(await getApplicationSupportDirectory()).path}/$pageTranslateOverridesDirGlitch',
    );
    if (await dir.exists()) {
      await for (final file in dir.list()) {
        if (file is File &&
            RegExp(r'^\d+$').hasMatch(file.uri.pathSegments.last)) {
          await file.writeAsString('null', flush: true);
        }
      }
    }
    titleReaderSettingsChangedGlitch.value++;
  });
}

final effectivePageTranslateProviderGlitch =
    Provider.family<AsyncValue<PageTranslateSettingGlitch>, int?>((ref, id) {
      final fallback = ref.watch(pageTranslateProviderGlitch);
      if (id == null) return fallback;
      return ref
          .watch(pageTranslateOverrideProviderGlitch(id))
          .when(
            data: (value) => value == null ? fallback : AsyncData(value),
            loading: () => const AsyncLoading(),
            error: (error, stack) => AsyncError(error, stack),
          );
    });

final _inFlight = <String, _PageTranslation>{};

class _PageTranslation {
  final cancellation = GlitchRequestCancellation();
  final listeners = <Object, ValueChanged<String>?>{};
  late Future<List<TranslatedBlockGlitch>> result;
  String? _stage;

  void stage(String value) {
    _stage = value;
    for (final listener in listeners.values.toList()) {
      listener?.call(value);
    }
  }

  Future<List<TranslatedBlockGlitch>> join(
    String key,
    GlitchRequestCancellation? caller,
    ValueChanged<String>? onStage,
  ) async {
    final id = Object();
    listeners[id] = onStage;
    if (_stage case final stage?) onStage?.call(stage);
    final canceled = Completer<List<TranslatedBlockGlitch>>();
    final detach = caller?.listen(() {
      canceled.completeError(const GlitchRequestCancelled());
    });
    try {
      return await Future.any([result, canceled.future]);
    } finally {
      detach?.call();
      listeners.remove(id);
      if (listeners.isEmpty) {
        if (identical(_inFlight[key], this)) _inFlight.remove(key);
        cancellation.cancel();
      }
    }
  }
}

Future<File> _cacheFile(
  String path,
  String source,
  String target,
  String ocr,
  String context,
) async {
  final digest = await compute(_fileDigestGlitch, path);
  final key = sha256.convert(
    utf8.encode(jsonEncode(['page-v2', digest, source, target, ocr, context])),
  );
  return File(
    '${(await getApplicationSupportDirectory()).path}/glitch_translate/$key.json',
  );
}

Future<String> _fileDigestGlitch(String path) async =>
    (await sha256.bind(File(path).openRead()).first).toString();

Future<void> storePageTranslationGlitch(
  String path,
  List<TranslatedBlockGlitch> blocks, {
  required String source,
  required String target,
  required String ocr,
  required String series,
  required String assistant,
}) async => writeJsonFileGlitch(
  await _cacheFile(
    path,
    source,
    target,
    ocr,
    jsonEncode([assistant.trim(), series]),
  ),
  [for (final b in blocks) b.toJson()],
);

Future<List<TranslatedBlockGlitch>> translatePageGlitch(
  String path, {
  required String source,
  required String target,
  String ocr = PageTranslateSettingGlitch.ocrPlatform,
  String? series,
  String? chapter,
  int? page,
  ValueChanged<String>? onStage,
  GlitchRequestCancellation? cancellation,
}) {
  cancellation?.throwIfCancelled();
  final useAssistant = PageTranslateSettingGlitch.isAssistant(ocr);
  final assistant = RemoteUpscaleConfigStoreGlitch.current;
  final context = useAssistant
      ? jsonEncode([assistant.url.trim(), series])
      : '';
  final key = jsonEncode([path, source, target, ocr, context]);
  final existing = _inFlight[key];
  if (existing != null) return existing.join(key, cancellation, onStage);
  final work = _PageTranslation();
  _inFlight[key] = work;
  work.result = Future<List<TranslatedBlockGlitch>>.sync(() async {
    try {
      final cache = await _cacheFile(path, source, target, ocr, context);
      if (await cache.exists()) {
        try {
          final json = jsonDecode(await cache.readAsString()) as List;
          return [
            for (final item in json)
              TranslatedBlockGlitch.fromJson(item as Map<String, dynamic>),
          ];
        } catch (error) {
          if (error is! FormatException &&
              error is! TypeError &&
              error is! RangeError) {
            rethrow;
          }
        }
      }
      if (useAssistant && assistant.url.trim().isEmpty) {
        throw const HttpException('assistant_not_configured');
      }
      work.cancellation.throwIfCancelled();
      work.stage('recognize');
      List<TextBlockGlitch> blocks;
      String? pageHash;
      if (useAssistant) {
        work.stage('assistant');
        final recognized = await assistantRecognizePageGlitch(
          assistant.url,
          assistant.token,
          await File(path).readAsBytes(),
          lang: source,
          target: target,
          series: series,
          chapter: chapter,
          page: page,
          cancellation: work.cancellation,
        );
        blocks = recognized.blocks;
        pageHash = recognized.pageHash;
      } else {
        blocks = groupLinesGlitch(
          await recognizePageGlitch(path, source),
          lang: source,
        );
      }
      final detectedText = blocks.isNotEmpty;
      blocks = blocks.where((block) => block.text.trim().isNotEmpty).toList();
      if (detectedText && blocks.isEmpty) {
        throw const HttpException('no_text_recognized');
      }
      work.cancellation.throwIfCancelled();
      work.stage('translate');
      final texts = [for (final b in blocks) b.text];
      final translated = blocks.every((b) => b.translation != null)
          ? [for (final b in blocks) b.translation!]
          : useAssistant
          ? await assistantTranslateMangaGlitch(
              assistant.url,
              assistant.token,
              texts,
              source: source,
              target: target,
              series: series,
              chapter: chapter,
              page: page,
              pageHash: pageHash,
              blocks: blocks,
              cancellation: work.cancellation,
            )
          : await translateTextsGlitch(texts, source, target);
      work.cancellation.throwIfCancelled();
      final result = [
        for (var i = 0; i < blocks.length && i < translated.length; i++)
          TranslatedBlockGlitch(
            blocks[i].rect,
            blocks[i].text,
            translated[i],
            plain: blocks[i].plain,
          ),
      ];
      await cache.parent.create(recursive: true);
      work.cancellation.throwIfCancelled();
      final staged = await File('${cache.path}.tmp-${identityHashCode(work)}')
          .create();
      try {
        await staged.writeAsString(
          jsonEncode([for (final b in result) b.toJson()]),
          flush: true,
        );
        work.cancellation.throwIfCancelled();
        await staged.rename(cache.path);
      } finally {
        if (await staged.exists()) await staged.delete();
      }
      return result;
    } finally {
      if (identical(_inFlight[key], work)) _inFlight.remove(key);
    }
  });
  return work.join(key, cancellation, onStage);
}
