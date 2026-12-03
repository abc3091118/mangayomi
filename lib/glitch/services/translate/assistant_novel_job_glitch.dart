import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:mangayomi/glitch/services/isolate_service_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_client_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_ocr_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';

Future<bool> assistantNovelJobsGlitch(String url, String token) async {
  try {
    final (code, body) = await _json(
      'GET',
      remoteUpscaleEndpointGlitch(url, 'v1/health'),
      token,
    );
    final jobs = body?['download_jobs'];
    return code == 200 &&
        jobs is Map &&
        jobs['kinds'] is List &&
        (jobs['kinds'] as List).contains('novel');
  } catch (_) {
    return false;
  }
}

String assistantNovelJobKeyGlitch(
  String identity,
  String source,
  String target,
  List<String> texts,
) => sha1
    .convert(
      utf8.encode(
        '$identity|novel|$source|$target|'
        '${sha1.convert(utf8.encode(jsonEncode(texts)))}',
      ),
    )
    .toString();

Future<List<String>> assistantNovelJobGlitch(
  String url,
  String token,
  List<String> texts, {
  required String source,
  required String target,
  required String identity,
  String? series,
  String? chapter,
  GlitchRequestCancellation? cancellation,
  Duration interval = const Duration(seconds: 3),
}) async {
  if (assistantNovelTooLargeGlitch(texts)) {
    throw const HttpException('too_large');
  }
  final job = remoteUpscaleEndpointGlitch(
    url,
    'v1/download/job/${assistantNovelJobKeyGlitch(identity, source, target, texts)}',
  );
  Future<Map<String, dynamic>> register() async {
    cancellation?.throwIfCancelled();
    final (code, body) = await _json('PUT', job, token, {
      'kind': 'novel',
      'texts': texts,
      'source': source,
      'target': target,
      if (series != null && series.isNotEmpty)
        'series': assistantNameGlitch(series),
      if (chapter != null && chapter.isNotEmpty)
        'chapter': assistantNameGlitch(chapter),
      'title': ?chapter,
    });
    if (code < 200 || code >= 300 || body == null) {
      throw HttpException(_error(code, body));
    }
    return body;
  }

  var status = await register();
  while (status['state'] != 'complete') {
    if (status['state'] == 'failed') {
      unawaited(_json('DELETE', job, token).catchError((_) => (0, null)));
      throw HttpException('${status['error'] ?? 'failed'}');
    }
    await _wait(interval, cancellation);
    final (code, body) = await _json('GET', job, token);
    if (code == 404) {
      status = await register();
    } else if (code != 200 || body == null) {
      throw HttpException(_error(code, body));
    } else {
      status = body;
    }
  }
  cancellation?.throwIfCancelled();
  final (code, bytes) = await assistantRequestGlitch(
    'GET',
    job.replace(path: '${job.path}/result'),
    token,
    maxBytes: 16 << 20,
  );
  final dynamic decoded = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
  if (code != 200) {
    throw HttpException(
      _error(code, decoded is Map<String, dynamic> ? decoded : null),
    );
  }
  final dynamic out = decoded is Map ? decoded['texts'] : null;
  if (out is! List ||
      out.length != texts.length ||
      out.any((t) => t is! String || t.length > 16384)) {
    throw const HttpException('bad_response');
  }
  unawaited(_json('DELETE', job, token).catchError((_) => (0, null)));
  cancellation?.throwIfCancelled();
  return out.cast<String>();
}

String _error(int code, Map<String, dynamic>? body) {
  final error = body?['error'];
  return switch (error) {
    {'code': final String code} => code,
    final String code => code,
    _ => 'HTTP $code',
  };
}

Future<void> _wait(Duration duration, GlitchRequestCancellation? cancellation) {
  final done = Completer<void>();
  final timer = Timer(duration, done.complete);
  final detach = cancellation?.listen(() {
    if (!done.isCompleted) done.completeError(const GlitchRequestCancelled());
  });
  return done.future.whenComplete(() {
    timer.cancel();
    detach?.call();
  });
}

Future<(int, Map<String, dynamic>?)> _json(
  String method,
  Uri url,
  String token, [
  Map<String, Object?>? body,
]) async {
  final (code, bytes) = await assistantRequestGlitch(
    method,
    url,
    token,
    body: body,
  );
  final decoded = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
  return (code, decoded is Map<String, dynamic> ? decoded : null);
}
