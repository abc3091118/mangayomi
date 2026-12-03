import 'package:flutter/foundation.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mangayomi/glitch/services/isolate_service_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';

HttpClient assistantClientGlitch = _newClient();

HttpClient _newClient() => HttpClient()
  ..connectionTimeout = const Duration(seconds: 15)
  ..idleTimeout = const Duration(seconds: 120);

void assistantClientResetGlitch() {
  assistantClientGlitch.close(force: true);
  assistantClientGlitch = _newClient();
}

dynamic _decode(Uint8List bytes) => jsonDecode(utf8.decode(bytes));

Future<dynamic> assistantPostGlitch(
  String url,
  String token,
  String path,
  Map<String, Object?> body, {
  Duration timeout = const Duration(minutes: 3),
  int maxBytes = 1024 * 1024,
  GlitchRequestCancellation? cancellation,
}) async {
  cancellation?.throwIfCancelled();
  HttpClientRequest? pending;
  StreamSubscription<List<int>>? reading;
  final done = Completer<void>();
  void abort(Object error) {
    pending?.abort(error);
    reading?.cancel();
    if (reading != null && !done.isCompleted) done.completeError(error);
  }

  final deadline = Timer(timeout, () => abort(const HttpException('timeout')));
  final detach = cancellation?.listen(
    () => abort(const GlitchRequestCancelled()),
  );
  try {
    final request = await assistantClientGlitch.postUrl(
      remoteUpscaleEndpointGlitch(url, path),
    );
    pending = request;
    cancellation?.throwIfCancelled();
    request.headers.contentType = ContentType.json;
    if (token.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    request.write(jsonEncode(body));
    final response = await request.close();
    final bytes = BytesBuilder(copy: false);
    reading = response.listen(
      (chunk) {
        if (bytes.length + chunk.length > maxBytes) {
          abort(const HttpException('bad_response'));
          return;
        }
        bytes.add(chunk);
      },
      onError: done.completeError,
      onDone: done.complete,
      cancelOnError: true,
    );
    await done.future;
    if (response.statusCode == 404) {
      throw const HttpException('assistant_update_required');
    }
    final data = bytes.takeBytes();
    final dynamic decoded = data.length > 64 * 1024
        ? await compute(_decode, data)
        : _decode(data);
    if (response.statusCode != HttpStatus.ok) {
      final code = decoded is Map && decoded['error'] is Map
          ? decoded['error']['code']
          : null;
      throw HttpException(
        code is String ? code : 'HTTP ${response.statusCode}',
      );
    }
    cancellation?.throwIfCancelled();
    return decoded;
  } catch (_) {
    cancellation?.throwIfCancelled();
    rethrow;
  } finally {
    detach?.call();
    deadline.cancel();
  }
}
