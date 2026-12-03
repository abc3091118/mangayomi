import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:mangayomi/glitch/services/translate/novel_translation_runtime_glitch.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/glitch/providers/download_translate_setting_glitch.dart';
import 'package:mangayomi/glitch/services/isolate_service_glitch.dart';
import 'package:mangayomi/glitch/services/reader/reading_session_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/upscale_glitch.dart'
    show titleReaderSettingsChangedGlitch;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/repositories/download_repository.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/services/archive_reader/providers/archive_reader_providers.dart';
import 'package:mangayomi/services/downloaded_chapter.dart';
import 'package:mangayomi/utils/downloaded_page_file.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

typedef DownloadTranslatePageGlitch = Future<Object?> Function(
  String path, {
  required String source,
  required String target,
  String ocr,
  String? series,
  String? chapter,
  int? page,
  GlitchRequestCancellation? cancellation,
});

typedef ArchivePagesGlitch = ({
  List<Uint8List? Function()> pages,
  Future<void> Function() close,
});

Future<void> translateDownloadedChapterGlitch({
  required Chapter chapter,
  required DownloadedChapter downloaded,
  required PageTranslateSettingGlitch setting,
  required Locale locale,
  required Future<ArchivePagesGlitch> Function(String path) archivePages,
  required DownloadTranslatePageGlitch translate,
  GlitchRequestCancellation? cancellation,
  Future<bool> Function()? allowed,
}) async {
  final manga = chapter.manga.value;
  final source = setting.resolvedSource(manga?.lang);
  final target = setting.resolvedTarget(locale);
  if (source == target) return;
  final archive = downloaded.archive;
  final opened = archive == null ? null : await archivePages(archive.path);
  Directory? temporary;
  try {
    if (archive != null) {
      temporary = await Directory.systemTemp.createTemp(
        'glitch_download_translate_',
      );
    }
    final pages = opened?.pages ?? const <Uint8List? Function()>[];
    final count = archive == null ? downloaded.pageCount : pages.length;
    for (var i = 0; i < count; i++) {
      cancellation?.throwIfCancelled();
      if (allowed != null && !await allowed()) {
        throw const GlitchRequestCancelled();
      }
      cancellation?.throwIfCancelled();
      final bytes = archive == null ? null : pages[i]();
      final file = archive == null
          ? await findDownloadedPageFileAsync(downloaded.pagesDirectory!, i)
          : bytes == null
          ? null
          : await File('${temporary!.path}/$i${detectImageExtension(bytes)}')
                .writeAsBytes(bytes);
      if (file == null) {
        throw FileSystemException('Missing downloaded page $i', archive?.path);
      }
      final path = file.path;
      try {
        await translate(
          path,
          source: source,
          target: target,
          ocr: setting.ocr,
          series: manga == null ? null : '${manga.source}/${manga.name}',
          chapter: chapter.name,
          page: i,
          cancellation: cancellation,
        );
      } on HttpException catch (error) {
        if (error.message != 'no_text_regions') rethrow;
      } finally {
        if (archive != null) {
          await file.delete();
        }
      }
    }
  } finally {
    try {
      await opened?.close();
    } finally {
      await temporary?.delete(recursive: true);
    }
  }
}

Future<ArchivePagesGlitch> zipPagesGlitch(String path) async {
  final input = InputFileStream(path);
  try {
    final files =
        ZipDecoder()
            .decodeStream(input)
            .files
            .where(
              (file) =>
                  file.isFile &&
                  !p.basename(file.name).startsWith('.') &&
                  isRecognizedImageFile(file.name),
            )
            .toList()
          // ignore: invalid_use_of_visible_for_testing_member
          ..sort((a, b) => compareArchiveReaderPaths(a.name, b.name));
    return (
      pages: [
        for (final file in files)
          () {
            final bytes = file.readBytes();
            file.clear();
            return bytes;
          },
      ],
      close: input.close,
    );
  } catch (_) {
    await input.close();
    rethrow;
  }
}

Future<File> downloadTranslationMarkerGlitch(
  int chapterId, {
  required String source,
  required String target,
  required String ocr,
  required String assistant,
}) async => File(
  '${(await getApplicationSupportDirectory()).path}/glitch_translate/'
  'chapters-v2/${md5.convert(utf8.encode('$chapterId|$source|$target|$ocr|$assistant'))}',
);

Future<File> _deferredFile(int chapterId) async => File(
  '${(await getApplicationSupportDirectory()).path}/glitch_translate/'
  'deferred/$chapterId.json',
);

/// Page notes the assistant translated before the phone's upscale replaces
/// the page bytes; the download translate runner keys them afterwards.
Future<void> writeDeferredTranslationGlitch(
  int chapterId,
  List<List<TranslatedBlockGlitch>?> pages, {
  required String source,
  required String target,
  required String ocr,
  required String assistant,
}) async => writeJsonFileGlitch(await _deferredFile(chapterId), {
  'source': source,
  'target': target,
  'ocr': ocr,
  'assistant': assistant.trim(),
  'pages': [
    for (final blocks in pages)
      if (blocks == null) null else [for (final b in blocks) b.toJson()],
  ],
});

Future<List<List<TranslatedBlockGlitch>?>?> readDeferredTranslationGlitch(
  int chapterId, {
  required String source,
  required String target,
  required String ocr,
  required String assistant,
}) async {
  final file = await _deferredFile(chapterId);
  if (!await file.exists()) return null;
  // shortcut: a sidecar left by a deleted download still applies to a later
  // re-download of the same chapter id; add page digests if that bites.
  try {
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (json['source'] != source ||
        json['target'] != target ||
        json['ocr'] != ocr ||
        json['assistant'] != assistant.trim()) {
      return null;
    }
    return [
      for (final page in json['pages'] as List)
        if (page == null)
          null
        else
          [
            for (final block in page as List)
              TranslatedBlockGlitch.fromJson(block as Map<String, dynamic>),
          ],
    ];
  } catch (_) {
    return null;
  }
}

Future<void> deleteDeferredTranslationGlitch(int chapterId) async {
  final file = await _deferredFile(chapterId);
  if (await file.exists()) await file.delete();
}

DownloadTranslatePageGlitch deferredTranslatePageGlitch(
  List<List<TranslatedBlockGlitch>?> pages, {
  required String assistant,
  required DownloadTranslatePageGlitch fallback,
}) =>
    (
      path, {
      required source,
      required target,
      ocr = PageTranslateSettingGlitch.ocrPlatform,
      series,
      chapter,
      page,
      cancellation,
    }) async {
      final blocks = page == null || page >= pages.length ? null : pages[page];
      if (blocks == null || series == null) {
        return fallback(
          path,
          source: source,
          target: target,
          ocr: ocr,
          series: series,
          chapter: chapter,
          page: page,
          cancellation: cancellation,
        );
      }
      await storePageTranslationGlitch(
        path,
        blocks,
        source: source,
        target: target,
        ocr: ocr,
        series: series,
        assistant: assistant,
      );
      return blocks;
    };

final _baselineWrites = DbWriteQueue();

Future<Set<int>> downloadTranslationBaselineGlitch(
  File file,
  Set<int> completed,
) => _baselineWrites.run(() async {
  if (await file.exists()) {
    return (jsonDecode(await file.readAsString()) as List).cast<int>().toSet();
  }
  await writeJsonFileGlitch(file, completed.toList());
  return completed;
});

bool downloadTranslationForegroundGlitch(
  AppLifecycleState? state, {
  bool? mobile,
}) =>
    !(mobile ?? (Platform.isIOS || Platform.isAndroid)) ||
    state == null ||
    state == AppLifecycleState.resumed;

final downloadTranslateRunnerProviderGlitch =
    Provider<DownloadTranslateGlitch?>((ref) {
      if (ref.watch(downloadTranslateSettingProviderGlitch).asData?.value !=
          true) {
        return null;
      }
      final runner = DownloadTranslateGlitch(ref)..start();
      ref.onDispose(runner.dispose);
      return runner;
    });

class DownloadTranslateGlitch {
  DownloadTranslateGlitch(this.ref, {NovelTranslationRuntimeGlitch? runtime})
    : _runtime = runtime ?? NovelTranslationRuntimeGlitch();

  final Ref ref;
  final _done = <int>{};
  final _failedUntil = <int, DateTime>{};
  final NovelTranslationRuntimeGlitch _runtime;
  AppLifecycleListener? _lifecycle;
  Timer? _runtimeTimer;
  Future<bool>? _runtimeCheck;
  bool _foreground = true;
  bool _pendingDownloads = false, _handoff = false;
  StreamSubscription<List<Download>>? _pendingWatch;
  List<Download> _downloads = const [];
  bool _running = false, _dirty = false, _disposed = false;
  Set<int>? _initialIds, _baselineIds;
  GlitchRequestCancellation? _cancellation;
  StreamSubscription<List<Download>>? _watch;
  Timer? _retry, _debounce;

  void start() {
    _foreground = downloadTranslationForegroundGlitch(
      WidgetsBinding.instance.lifecycleState,
    );
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = downloadTranslationForegroundGlitch(state);
        if (_foreground) {
          _runtime.resume();
          _wake();
        }
        if (_remaining > 0) unawaited(_checkRuntime());
      },
    );
    _pendingWatch = downloadRepository.watchPendingStarted().listen((rows) {
      final pending = rows.any(
        (row) => row.chapter.value?.manga.value?.itemType == ItemType.manga,
      );
      if (pending == _pendingDownloads) return;
      if (_pendingDownloads && !pending) _handoff = true;
      _pendingDownloads = pending;
      unawaited(_checkRuntime());
      _wake();
    });
    _watch = downloadRepository.watchDownloaded().listen((rows) {
      _initialIds ??= rows.map((row) => row.id).whereType<int>().toSet();
      _downloads = rows;
      _wake();
    });
    ref.listen(pageTranslateProviderGlitch, (_, _) => _reset());
    ref.listen(remoteUpscaleConfigProviderGlitch, (_, _) => _reset());
    ref.listen(l10nLocaleStateProvider, (_, _) => _reset());
    titleReaderSettingsChangedGlitch.addListener(_reset);
    readingSessionGlitch.addListener(_session);
  }

  void dispose() {
    _disposed = true;
    _cancellation?.cancel();
    _retry?.cancel();
    _debounce?.cancel();
    _runtimeTimer?.cancel();
    _lifecycle?.dispose();
    unawaited(_runtime.close());
    titleReaderSettingsChangedGlitch.removeListener(_reset);
    readingSessionGlitch.removeListener(_session);
    unawaited(_watch?.cancel());
    unawaited(_pendingWatch?.cancel());
  }

  void _session() {
    if (readingSessionActiveGlitch) {
      _cancellation?.cancel();
    } else {
      _wake();
    }
    unawaited(_checkRuntime());
  }

  void _reset() {
    _done.clear();
    _failedUntil.clear();
    _cancellation?.cancel();
    _wake();
  }

  void _wake() {
    if (_disposed) return;
    _dirty = true;
    _debounce ??= Timer(const Duration(seconds: 3), () {
      _debounce = null;
      if (!_running && !_disposed) unawaited(_drain());
    });
  }

  Future<bool> _checkRuntime() => _runtimeCheck ??= _refreshRuntime()
      .whenComplete(() => _runtimeCheck = null);

  int get _remaining =>
      !readingSessionActiveGlitch &&
          (_cancellation != null || _pendingDownloads || _handoff)
      ? 1
      : 0;

  Future<bool> _refreshRuntime() async {
    if (_disposed) return false;
    final remaining = _remaining;
    final foreground = _foreground;
    final allowed = await _runtime.check(
      remaining: remaining,
      foreground: foreground,
      wifiOnly:
          (Platform.isIOS || Platform.isAndroid) &&
          ((await settingsRepository.currentAsync)?.downloadOnlyOnWifi ??
              false),
    );
    if (_disposed) return false;
    if (remaining != _remaining || foreground != _foreground) {
      return _refreshRuntime();
    }
    if (!allowed) _cancellation?.cancel();
    _runtimeTimer?.cancel();
    if (_remaining > 0) {
      _runtimeTimer = Timer(const Duration(seconds: 1), () {
        unawaited(_checkRuntime());
      });
    }
    return allowed;
  }

  Future<PageTranslateSettingGlitch?> _setting(int? mangaId) async {
    final override = mangaId == null
        ? null
        : await ref.read(pageTranslateOverrideProviderGlitch(mangaId).future);
    return override ?? await ref.read(pageTranslateProviderGlitch.future);
  }

  Future<File> _file(String name) async => File(
    '${(await getApplicationSupportDirectory()).path}/glitch_translate/$name',
  );

  Future<File> _marker(
    int chapterId,
    PageTranslateSettingGlitch setting,
    String assistant,
    String? lang,
  ) => downloadTranslationMarkerGlitch(
    chapterId,
    source: setting.resolvedSource(lang),
    target: setting.resolvedTarget(ref.read(l10nLocaleStateProvider)),
    ocr: setting.ocr,
    assistant: assistant,
  );

  Future<void> _drain() async {
    _running = true;
    try {
      while (_dirty && !_disposed) {
        _dirty = false;
        if (_initialIds == null) return;
        _baselineIds ??= await downloadTranslationBaselineGlitch(
          await _file('downloads_baseline.json'),
          _initialIds!,
        );
        for (final download in List.of(_downloads)) {
          if (_disposed || readingSessionActiveGlitch) return;
          final id = download.id;
          if (id == null || _baselineIds!.contains(id) || _done.contains(id)) {
            continue;
          }
          if (_failedUntil[id]?.isAfter(DateTime.now()) == true) continue;
          final chapter = download.chapter.value;
          final manga = chapter?.manga.value;
          if (chapter == null ||
              manga == null ||
              manga.itemType != ItemType.manga) {
            _done.add(id);
            continue;
          }
          final setting = await _setting(manga.id);
          if (setting == null || !setting.enabled || !setting.useAssistant) {
            _done.add(id);
            continue;
          }
          final assistant = (await RemoteUpscaleConfigStoreGlitch.read()).url
              .trim();
          if (assistant.isEmpty) return;
          final marker = await _marker(id, setting, assistant, manga.lang);
          if (await marker.exists()) {
            _done.add(id);
            continue;
          }
          final downloaded = await findDownloadedChapter(chapter);
          if (downloaded == null) {
            _done.add(id);
            continue;
          }
          if (_disposed || readingSessionActiveGlitch) return;
          final deferred = await readDeferredTranslationGlitch(
            id,
            source: setting.resolvedSource(manga.lang),
            target: setting.resolvedTarget(ref.read(l10nLocaleStateProvider)),
            ocr: setting.ocr,
            assistant: assistant,
          );
          final cancellation = _cancellation = GlitchRequestCancellation();
          try {
            await translateDownloadedChapterGlitch(
              chapter: chapter,
              downloaded: downloaded,
              setting: setting,
              locale: ref.read(l10nLocaleStateProvider),
              archivePages: zipPagesGlitch,
              translate: deferred == null
                  ? translatePageGlitch
                  : deferredTranslatePageGlitch(
                      deferred,
                      assistant: assistant,
                      fallback: translatePageGlitch,
                    ),
              cancellation: cancellation,
              allowed: _checkRuntime,
            );
            cancellation.throwIfCancelled();
            await marker.create(recursive: true);
            await deleteDeferredTranslationGlitch(id);
            _done.add(id);
            _failedUntil.remove(id);
          } on GlitchRequestCancelled {
            if (!_disposed && !readingSessionActiveGlitch) {
              _retry?.cancel();
              _retry = Timer(const Duration(seconds: 10), _wake);
            }
            return;
          } catch (error) {
            AppLogger.log(
              'Download translate: ${chapter.name}: $error',
              logLevel: LogLevel.warning,
            );
            _failedUntil[id] = DateTime.now().add(const Duration(minutes: 5));
            _retry?.cancel();
            _retry = Timer(const Duration(minutes: 5), _wake);
          }
        }
      }
    } catch (error) {
      AppLogger.log('Download translate: $error', logLevel: LogLevel.warning);
      if (!_disposed) {
        _retry?.cancel();
        _retry = Timer(const Duration(minutes: 5), _wake);
      }
    } finally {
      _cancellation = null;
      _handoff = false;
      _runtimeTimer?.cancel();
      await _runtimeCheck;
      if (!_disposed) await _checkRuntime();
      _running = false;
      if (_dirty && !_disposed) _wake();
    }
  }
}
