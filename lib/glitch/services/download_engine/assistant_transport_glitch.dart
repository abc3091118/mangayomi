import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:mangayomi/glitch/models/download_job_glitch.dart';
import 'package:mangayomi/glitch/services/download_manager/download_receipt_glitch.dart';
import 'package:mangayomi/glitch/services/file_setting_glitch.dart';
import 'package:mangayomi/glitch/services/http/hls_key_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_client_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_ocr_glitch.dart';
import 'package:mangayomi/glitch/services/translate/download_translate_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';
import 'package:mangayomi/glitch/services/wireguard/exit_route_glitch.dart';
import 'package:mangayomi/models/page.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:path/path.dart' as p;

import 'engine_glitch.dart';
import 'fetch_glitch.dart';
import 'hls_glitch.dart';
import 'transport_glitch.dart';

class DownloadAssistantGlitch {
  DownloadAssistantGlitch._();

  static final store = FileSettingGlitch<bool>(
    'glitch_download_assistant',
    false,
    decodeBoolFileGlitch,
  );

  static bool get current => store.current;
  static Future<void> load() => store.load();
}

String downloadAssistantKeyGlitch(String identity, String url) =>
    sha1.convert(utf8.encode('$identity|$url')).toString();

class _DeclinedGlitch implements Exception {
  const _DeclinedGlitch();
}

class AssistantDownloadTransportGlitch implements DownloadTransportGlitch {
  AssistantDownloadTransportGlitch({
    required this.fallbacks,
    this.config = _config,
    this.enabled = _enabled,
    this.active = _always,
    this.interval = const Duration(seconds: 3),
  });

  final List<DownloadTransportGlitch> Function() fallbacks;
  final RemoteUpscaleConfigGlitch Function() config;
  final bool Function() enabled;
  final bool Function() active;
  final Duration interval;
  final delegated = ValueNotifier<Set<int>>(const {});
  final _declined = <int>{};
  final _watch = <int, (String, int)>{};
  final _jobs =
      <
        int,
        ({RemoteUpscaleConfigGlitch settings, String key, List<String> urls})
      >{};
  DownloadEngineGlitch? _engine;
  Timer? _timer;
  bool _polling = false;
  static const pollConcurrency = 6;
  Set<String>? _kinds;
  String _probedFor = '';
  DateTime _probedAt = DateTime.fromMillisecondsSinceEpoch(0);
  Future<Set<String>>? _probing;

  static RemoteUpscaleConfigGlitch _config() =>
      RemoteUpscaleConfigStoreGlitch.current;
  static bool _enabled() => DownloadAssistantGlitch.current;
  static bool _always() => true;

  @override
  bool get detached => true;

  void attach(DownloadEngineGlitch engine) => _engine = engine;

  void detach() {
    _timer?.cancel();
    _timer = null;
    _engine = null;
  }

  bool get delegating => enabled() && config().active;

  @override
  bool accepts(DownloadTransferGlitch transfer) {
    if (!delegating ||
        transfer.id == 0 ||
        _declined.contains(transfer.id) ||
        !const {'video', 'hls', 'images'}.contains(transfer.kind) ||
        transfer.files.isEmpty) {
      return false;
    }
    final page = transfer.files.first;
    final scheme = Uri.tryParse(page.url)?.scheme;
    if (scheme != 'http' && scheme != 'https') return false;
    try {
      final exit = ExitRouteGlitch.of(page.headers);
      return exit == null || exit == exitAssistantGlitch;
    } on FormatException {
      return false;
    }
  }

  @override
  Future<void> transfer(
    DownloadTransferGlitch transfer,
    DownloadFetchGlitch fetch,
    void Function(double fraction) progress,
  ) async {
    final page = transfer.files.first;
    final images = transfer.kind == 'images';
    final output = File(
      images
          ? p.join(p.dirname(page.fileName!), '.glitch-assistant.zip')
          : page.fileName!,
    );
    if (images ? transfer.files.every(_received) : _verified(page, output)) {
      return;
    }
    final settings = config();
    if (!await _supported(settings, transfer.kind)) {
      return _forward(transfer, fetch, progress);
    }
    final key = downloadAssistantKeyGlitch(
      transfer.identity,
      images
          ? sha1
                .convert(
                  utf8.encode(transfer.files.map((f) => f.url).join('\n')),
                )
                .toString()
          : page.url,
    );
    final result = PageUrl(
      _endpoint(settings, '$key/result').toString(),
      headers: _auth(settings),
      fileName: output.path,
    );
    final subtitles = _subtitles(transfer);
    if (_verified(result, output)) {
      if (images) await _unpack(transfer, output, settings, key);
      await _finish(transfer.id, settings, key, subtitles);
      return;
    }
    final translate =
        transfer.translate != null &&
        await _supported(settings, 'post:translate');
    if (transfer.translate != null && !translate) {
      _translateLog(transfer, 'assistant without post:translate');
    }
    final Map<String, dynamic> status;
    try {
      var existing = await _status(settings, key);
      if (existing != null && existing['state'] == 'failed') {
        await _delete(settings, key);
        _failed(existing);
      }
      if (existing != null && translate && existing['post'] == null) {
        final stale = existing['state'] != 'complete';
        _translateLog(
          transfer,
          'job registered without translate${stale ? ', registering again' : ''}',
        );
        if (stale) {
          await _delete(settings, key);
          existing = null;
        }
      }
      status =
          existing ??
          await _register(settings, key, transfer, fetch, translate);
    } on _DeclinedGlitch {
      _declined.add(transfer.id);
      return _forward(transfer, fetch, progress);
    }
    if (status['state'] == 'complete') {
      if (status['post'] case {'error': final String error} when error != '') {
        AppLogger.log(
          'Glitch Assistant translate: $error',
          logLevel: LogLevel.warning,
        );
      }
      await _forward(
        _resultTransfer(transfer, result),
        fetch,
        (fraction) => progress(0.9 + fraction * 0.1),
      );
      if (images) await _unpack(transfer, output, settings, key);
      await _finish(transfer.id, settings, key, subtitles);
      return;
    }
    progress(_fraction(status) * 0.9);
    _watch[transfer.id] = (key, transfer.generation);
    delegated.value = {..._watch.keys};
    _timer ??= Timer.periodic(interval, (_) => unawaited(poll()));
    throw const DownloadHandedGlitch();
  }

  Future<void> poll() async {
    final engine = _engine;
    if (engine == null || _polling) return;
    _polling = true;
    try {
      final settings = config();
      final entries = _watch.entries.toList();
      for (var i = 0; i < entries.length; i += pollConcurrency) {
        await Future.wait(
          entries
              .skip(i)
              .take(pollConcurrency)
              .map((entry) => _pollOne(engine, settings, entry)),
        );
      }
    } finally {
      _polling = false;
      delegated.value = {..._watch.keys};
      if (_watch.isEmpty) {
        _timer?.cancel();
        _timer = null;
      }
    }
  }

  Future<void> _pollOne(
    DownloadEngineGlitch engine,
    RemoteUpscaleConfigGlitch settings,
    MapEntry<int, (String, int)> entry,
  ) async {
    final MapEntry(key: id, value: (key, generation)) = entry;
    final row = engine.store.row(id);
    if (row == null || row.generation != generation) {
      _watch.remove(id);
      await _delete(settings, key);
      return;
    }
    if (DownloadStageGlitch.of(row) != DownloadStageGlitch.handed) {
      _watch.remove(id);
      return;
    }
    Map<String, dynamic>? status;
    try {
      status = await _status(settings, key);
    } catch (_) {
      status = null;
    }
    final state = status?['state'];
    if (status == null || state == 'complete' || state == 'failed') {
      _watch.remove(id);
      await engine.returned(id);
      return;
    }
    final percent = (_fraction(status) * 90).floor();
    if (row.succeeded != percent) {
      await engine.store.progress(id, generation, percent);
    }
  }

  Future<Uint8List?> subtitle(int id, String url) async {
    final job = _jobs[id];
    final index = job?.urls.indexOf(url) ?? -1;
    if (job == null || index < 0) return null;
    final address = _endpoint(job.settings, '${job.key}/subtitle/$index');
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final (code, bytes) = await _send('GET', address, job.settings);
        if (code == 200) return bytes;
        if (code != 409) return null;
      } catch (_) {
        return null;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    return null;
  }

  Future<void> release(int id) async {
    final job = _jobs.remove(id);
    if (job != null) await _delete(job.settings, job.key);
  }

  Future<void> _finish(
    int id,
    RemoteUpscaleConfigGlitch settings,
    String key,
    List<({String label, String url})> subtitles,
  ) async {
    if (subtitles.isEmpty) return _delete(settings, key);
    _jobs[id] = (
      settings: settings,
      key: key,
      urls: [for (final track in subtitles) track.url],
    );
  }

  static List<({String label, String url})> _subtitles(
    DownloadTransferGlitch transfer,
  ) => [
    for (final track in transfer.subtitles.take(32))
      if ((track.label?.trim() ?? '').isNotEmpty &&
          (track.file?.trim() ?? '').startsWith('http'))
        (label: track.label!.trim(), url: track.file!.trim()),
  ];

  Future<void> _unpack(
    DownloadTransferGlitch transfer,
    File zip,
    RemoteUpscaleConfigGlitch settings,
    String key,
  ) async {
    try {
      final input = InputFileStream(zip.path);
      try {
        await _extract(transfer, input, settings.url);
      } finally {
        await input.close();
      }
    } catch (error) {
      _remove(zip);
      await _delete(settings, key);
      if (error is DownloadFaultGlitch) rethrow;
      throw DownloadRetryGlitch('Glitch Assistant archive: $error');
    }
    _remove(zip);
  }

  static Future<void> _extract(
    DownloadTransferGlitch transfer,
    InputFileStream input,
    String assistant,
  ) async {
    final files = ZipDecoder()
        .decodeStream(input)
        .files
        .where((file) => file.isFile && !p.basename(file.name).startsWith('.'));
    final entries = files.where((file) => !file.name.endsWith('.json')).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final notes = {
      for (final file in files)
        if (file.name.endsWith('.json'))
          p.basenameWithoutExtension(file.name): file,
    };
    if (entries.length != transfer.files.length) {
      throw const FormatException('Page count mismatch');
    }
    final translate = transfer.translate;
    final deferred = <List<TranslatedBlockGlitch>?>[];
    var translated = 0;
    for (var index = 0; index < entries.length; index++) {
      final bytes = entries[index].readBytes()!;
      entries[index].clear();
      final page = await storeDownloadedPageGlitch(
        transfer.files[index],
        bytes,
      );
      final note = translate == null
          ? null
          : notes[p.basenameWithoutExtension(entries[index].name)];
      final blocks = note == null ? null : _blocks(note);
      note?.clear();
      if (translate?.deferred ?? false) {
        deferred.add(blocks);
      } else if (blocks != null) {
        await storePageTranslationGlitch(
          page.path,
          blocks,
          source: translate!.source,
          target: translate.target,
          ocr: translate.ocr,
          series: translate.series,
          assistant: assistant,
        );
        translated++;
      }
    }
    if (translate == null) return;
    if (translate.deferred) {
      if (deferred.any((blocks) => blocks != null)) {
        await writeDeferredTranslationGlitch(
          transfer.id,
          deferred,
          source: translate.source,
          target: translate.target,
          ocr: translate.ocr,
          assistant: assistant,
        );
      }
    } else if (translated == entries.length) {
      await (await downloadTranslationMarkerGlitch(
        transfer.id,
        source: translate.source,
        target: translate.target,
        ocr: translate.ocr,
        assistant: assistant.trim(),
      )).create(recursive: true);
    }
  }

  static List<TranslatedBlockGlitch>? _blocks(ArchiveFile note) {
    try {
      final blocks = assistantPageResultGlitch(
        jsonDecode(utf8.decode(note.readBytes()!)),
      ).blocks.where((block) => block.text.trim().isNotEmpty);
      if (blocks.any((block) => block.translation == null)) return null;
      return [
        for (final block in blocks)
          TranslatedBlockGlitch(
            block.rect,
            block.text,
            block.translation!,
            plain: block.plain,
          ),
      ];
    } catch (_) {
      return null;
    }
  }

  static void _remove(File zip) {
    for (final file in [zip, File('${zip.path}.complete-glitch')]) {
      try {
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
    }
  }

  static bool _received(PageUrl page) {
    final existing = downloadedImageGlitch(page.fileName!);
    return existing != null && verifiedDownloadFile(page, existing);
  }

  static void _translateLog(DownloadTransferGlitch transfer, String why) =>
      AppLogger.log(
        'Glitch Assistant translate: ${transfer.title}: $why',
        logLevel: LogLevel.warning,
      );

  Never _failed(Map<String, dynamic> status) {
    final code = status['http_status'] as int?;
    final error = '${status['error'] ?? 'failed'}';
    if (code == 401 || code == 403 || code == 451) {
      throw const _DeclinedGlitch();
    }
    if ((code != null && code >= 400 && code < 500) ||
        error == 'hls_segment_markup') {
      throw DownloadRetryGlitch('Glitch Assistant: $error', refresh: true);
    }
    throw StateError('Glitch Assistant: $error');
  }

  Future<void> _forward(
    DownloadTransferGlitch transfer,
    DownloadFetchGlitch fetch,
    void Function(double fraction) progress,
  ) async {
    final next = fallbacks().firstWhere(
      (candidate) => !identical(candidate, this) && candidate.accepts(transfer),
      orElse: () => throw const DownloadFatalGlitch('No transport available'),
    );
    if (!next.detached && !active()) {
      throw const DownloadBlockedGlitch(DownloadWaitGlitch.app);
    }
    await next.transfer(transfer, fetch, progress);
  }

  static DownloadTransferGlitch _resultTransfer(
    DownloadTransferGlitch transfer,
    PageUrl result,
  ) => DownloadTransferGlitch(
    kind: 'video',
    files: [result],
    temp: transfer.temp,
    id: transfer.id,
    generation: transfer.generation,
    title: transfer.title,
    series: transfer.series,
    wifiOnly: transfer.wifiOnly,
    system: transfer.system,
    identity: transfer.identity,
  );

  Future<Map<String, dynamic>> _register(
    RemoteUpscaleConfigGlitch settings,
    String key,
    DownloadTransferGlitch transfer,
    DownloadFetchGlitch fetch,
    bool translate,
  ) async {
    final page = transfer.files.first;
    var url = page.url;
    if (transfer.kind == 'hls') {
      url = (await loadHlsGlitch(
        fetch,
        url,
        HlsKeyGlitch.strip(page.headers),
      )).url;
    }
    final (code, body) = await _json(
      'PUT',
      _endpoint(settings, key),
      settings,
      {
        'kind': transfer.kind,
        if (transfer.kind == 'images')
          'urls': [for (final file in transfer.files) file.url]
        else
          'url': url,
        'headers': ExitRouteGlitch.strip(page.headers) ?? const {},
        if (transfer.translate case final post? when translate)
          'post': {
            'translate': {
              'source': post.source,
              'target': post.target,
              'series': assistantNameGlitch(post.series),
              'chapter': assistantNameGlitch(transfer.title),
            },
          },
        if (_subtitles(transfer) case final subtitles when subtitles.isNotEmpty)
          'subtitles': [
            for (final track in subtitles)
              {'label': track.label, 'url': track.url},
          ],
        'title': transfer.title,
      },
    );
    _check(code);
    if (body == null) {
      throw const FormatException('Glitch Assistant sent an unreadable answer');
    }
    return body;
  }

  Future<Map<String, dynamic>?> _status(
    RemoteUpscaleConfigGlitch settings,
    String key,
  ) async {
    final (code, body) = await _json('GET', _endpoint(settings, key), settings);
    if (code == 404) return null;
    _check(code);
    return body;
  }

  Future<void> _delete(RemoteUpscaleConfigGlitch settings, String key) async {
    try {
      await _json('DELETE', _endpoint(settings, key), settings);
    } catch (_) {}
  }

  Future<bool> _supported(RemoteUpscaleConfigGlitch settings, String kind) {
    final signature = '${settings.url}|${settings.token}';
    final known = _kinds;
    if (known != null &&
        _probedFor == signature &&
        (known.contains(kind) ||
            DateTime.now().difference(_probedAt) <
                const Duration(seconds: 60))) {
      return Future.value(known.contains(kind));
    }
    return (_probing ??= _probe(settings)
            .then((value) {
              _kinds = value;
              _probedFor = signature;
              _probedAt = DateTime.now();
              return value;
            })
            .whenComplete(() => _probing = null))
        .then((kinds) => kinds.contains(kind));
  }

  Future<Set<String>> _probe(RemoteUpscaleConfigGlitch settings) async {
    try {
      final (code, body) = await _json(
        'GET',
        remoteUpscaleEndpointGlitch(settings.url, 'v1/health'),
        settings,
      );
      final jobs = body?['download_jobs'];
      if (code != 200 || jobs is! Map) return const {};
      return {
        ...switch (jobs['kinds']) {
          final List kinds => {for (final kind in kinds) '$kind'},
          _ => const {'video', 'hls'},
        },
        if (jobs['post'] case final List post)
          for (final name in post) 'post:$name',
      };
    } catch (_) {
      return const {};
    }
  }

  static void _check(int code) {
    if (code >= 200 && code < 300) return;
    if (code == 429 || code >= 500) {
      throw HttpException('Glitch Assistant HTTP $code');
    }
    throw const _DeclinedGlitch();
  }

  static Future<(int, Map<String, dynamic>?)> _json(
    String method,
    Uri url,
    RemoteUpscaleConfigGlitch settings, [
    Map<String, Object?>? body,
  ]) async {
    final (code, bytes) = await _send(method, url, settings, body);
    final decoded = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    return (code, decoded is Map<String, dynamic> ? decoded : null);
  }

  static Future<(int, Uint8List)> _send(
    String method,
    Uri url,
    RemoteUpscaleConfigGlitch settings, [
    Map<String, Object?>? body,
  ]) => assistantRequestGlitch(method, url, settings.token, body: body);

  static Map<String, String> _auth(RemoteUpscaleConfigGlitch settings) => {
    if (settings.token.isNotEmpty)
      HttpHeaders.authorizationHeader: 'Bearer ${settings.token}',
  };

  static Uri _endpoint(RemoteUpscaleConfigGlitch settings, String tail) =>
      remoteUpscaleEndpointGlitch(settings.url, 'v1/download/job/$tail');

  static double _fraction(Map<String, dynamic> status) {
    final total = (status['total'] as num?)?.toDouble() ?? 0;
    final size = (status['size'] as num?)?.toDouble() ?? 0;
    final fraction = total > 0
        ? ((status['done'] as num?)?.toDouble() ?? 0) / total
        : size > 0
        ? ((status['bytes'] as num?)?.toDouble() ?? 0) / size
        : 0.0;
    return fraction.clamp(0, 1).toDouble();
  }

  static bool _verified(PageUrl page, File file) =>
      file.existsSync() && verifiedDownloadFile(page, file);
}
