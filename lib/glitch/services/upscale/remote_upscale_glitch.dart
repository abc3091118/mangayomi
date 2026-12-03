import 'package:mangayomi/glitch/services/wireguard/exit_tunnels_glitch.dart';
import 'package:mangayomi/glitch/services/file_setting_glitch.dart';
import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';

import 'janai_auto_glitch.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:mangayomi/glitch/services/upscale/png_black_check_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/upscale_glitch.dart';

const remoteUpscaleDefaultFormatGlitch = 'jpeg';
const remoteUpscaleMaxConcurrencyGlitch = 100;

const remoteUpscaleFormatsGlitch = ['jpeg', 'webp', 'avif', 'png'];
const remoteUpscaleJpegQualityGlitch = 92;
const remoteUpscaleWebpQualityGlitch = 90;
const remoteUpscaleAvifQualityGlitch = 70;

Future<List<String>> remoteUpscaleFormatsForDeviceGlitch() async {
  if (Platform.isWindows || Platform.isLinux) return const ['jpeg', 'png'];
  return await remoteUpscaleAvifSupportedGlitch()
      ? remoteUpscaleFormatsGlitch
      : const ['jpeg', 'webp', 'png'];
}

Future<bool> remoteUpscaleAvifSupportedGlitch([
  DeviceInfoPlugin? deviceInfo,
]) async {
  try {
    final info = deviceInfo ?? DeviceInfoPlugin();
    if (Platform.isAndroid) {
      return (await info.androidInfo).version.sdkInt >= 31;
    }
    if (Platform.isIOS) {
      return _majorVersion((await info.iosInfo).systemVersion) >= 16;
    }
    if (Platform.isMacOS) return (await info.macOsInfo).majorVersion >= 13;
  } catch (_) {}
  return false;
}

int _majorVersion(String version) =>
    int.tryParse(version.split('.').first.trim()) ?? 0;

int remoteUpscaleQualityForGlitch(String format) => switch (format) {
  'webp' => remoteUpscaleWebpQualityGlitch,
  'avif' => remoteUpscaleAvifQualityGlitch,
  _ => remoteUpscaleJpegQualityGlitch,
};

class RemoteUpscaleConfigGlitch {
  const RemoteUpscaleConfigGlitch({
    this.enabled = false,
    this.url = '',
    this.token = '',
    this.format = remoteUpscaleDefaultFormatGlitch,
    this.concurrency = 1,
    this.mode = 0,
  });

  final bool enabled;
  final String url;
  final String token;

  final int mode;

  final int concurrency;

  final String format;

  bool get active => enabled && url.trim().isNotEmpty;

  bool activeFor(int mode) =>
      mode != MangaUpscaleModeGlitch.janaiSpan.nativeMode &&
      url.trim().isNotEmpty &&
      (enabled || mode == -1);

  int modelFor(int mode) => mode != 0 && this.mode == 0 && mode != -1
      ? mode
      : this.mode == 0
      ? 5
      : this.mode;

  MangaUpscaleModeGlitch modelOr(MangaUpscaleModeGlitch reader) =>
      active && mode != 0 && !reader.localOnly
      ? MangaUpscaleModeGlitch.fromNative(mode)
      : reader;

  RemoteUpscaleConfigGlitch copyWith({
    bool? enabled,
    String? url,
    String? token,
    String? format,
    int? concurrency,
    int? mode,
  }) => RemoteUpscaleConfigGlitch(
    enabled: enabled ?? this.enabled,
    url: url ?? this.url,
    token: token ?? this.token,
    format: format ?? this.format,
    concurrency: (concurrency ?? this.concurrency).clamp(
      1,
      remoteUpscaleMaxConcurrencyGlitch,
    ),
    mode: normalizeJaNaiModeGlitch(mode ?? this.mode),
  );

  Map<String, Object> toJson() => {
    'enabled': enabled,
    'url': url,
    'token': token,
    'format': format,
    'concurrency': concurrency,
    'mode': normalizeJaNaiModeGlitch(mode),
  };

  factory RemoteUpscaleConfigGlitch.fromJson(Map<String, dynamic> json) =>
      RemoteUpscaleConfigGlitch(
        enabled: json['enabled'] == true,
        url: (json['url'] as String? ?? '').trim(),
        token: (json['token'] as String? ?? '').trim(),
        format: remoteUpscaleFormatsGlitch.contains(json['format'])
            ? json['format'] as String
            : remoteUpscaleDefaultFormatGlitch,
        concurrency: switch (json['concurrency']) {
          final int n => n.clamp(1, remoteUpscaleMaxConcurrencyGlitch),
          _ => 1,
        },
        mode: switch (json['mode']) {
          final int n when remoteUpscaleModeNameGlitch(n) != null =>
            normalizeJaNaiModeGlitch(n),
          _ => 0,
        },
      );
}

class RemoteUpscaleConfigStoreGlitch {
  RemoteUpscaleConfigStoreGlitch._();

  static Future<File> Function() fileProvider = () async => File(
    '${(await getApplicationSupportDirectory()).path}/glitch_remote_upscale.json',
  );
  static Future<RemoteUpscaleConfigGlitch>? _cached;

  static RemoteUpscaleConfigGlitch current = const RemoteUpscaleConfigGlitch();

  static Future<RemoteUpscaleConfigGlitch> read() => _cached ??= _read();

  static Future<RemoteUpscaleConfigGlitch> _read() async {
    try {
      final text = await (await fileProvider()).readAsString();
      current = RemoteUpscaleConfigGlitch.fromJson(
        jsonDecode(text) as Map<String, dynamic>,
      );
    } catch (_) {
      current = const RemoteUpscaleConfigGlitch();
    }
    return current;
  }

  static Future<void> write(RemoteUpscaleConfigGlitch config) async {
    final file = await fileProvider();
    await writeJsonFileGlitch(file, config.toJson());
    current = config;
    _cached = Future.value(config);
    ExitTunnelsGlitch.instance.stopStale();
  }

  static void reset() {
    _cached = null;
    current = const RemoteUpscaleConfigGlitch();
  }
}

final remoteUpscaleConfigProviderGlitch =
    AsyncNotifierProvider<
      RemoteUpscaleConfigNotifierGlitch,
      RemoteUpscaleConfigGlitch
    >(RemoteUpscaleConfigNotifierGlitch.new);

class RemoteUpscaleConfigNotifierGlitch
    extends AsyncNotifier<RemoteUpscaleConfigGlitch>
    with SerialWritesGlitch<RemoteUpscaleConfigGlitch> {
  @override
  Future<RemoteUpscaleConfigGlitch> build() =>
      RemoteUpscaleConfigStoreGlitch.read();

  Future<void> set(RemoteUpscaleConfigGlitch config) => writeGlitch(() async {
    await RemoteUpscaleConfigStoreGlitch.write(config);
    return config;
  });
}

typedef RemoteUpscaleRequestGlitch = (
  String,
  String,
  int,
  int,
  String,
  String,
  String,
  int,
);

const remoteUpscaleMaxBytesGlitch = 32 * 1024 * 1024;

const remoteUpscaleFailedGlitch = -4;

String? remoteUpscaleModeNameGlitch(int mode) => switch (mode) {
  1 => 'waifu2x',
  2 => 'anime4k',
  3 => 'realcugan',
  4 => 'realesrgan',
  5 || 6 => 'janai',
  _ => null,
};

Uri remoteUpscaleEndpointGlitch(String url, String path) {
  final base = url.trim();
  return Uri.parse(base.endsWith('/') ? base : '$base/').resolve(path);
}

final _client = HttpClient()
  ..connectionTimeout = const Duration(seconds: 15)
  ..idleTimeout = const Duration(seconds: 120);

Future<void> _uploadTail = Future.value();

Future<int> remoteUpscaleProcessGlitch(
  RemoteUpscaleRequestGlitch request,
  Future<void> cancelled, {
  Duration timeout = const Duration(minutes: 5),
}) async {
  final previous = _uploadTail;
  final uploaded = Completer<void>();
  _uploadTail = uploaded.future;
  void submitted() {
    if (!uploaded.isCompleted) uploaded.complete();
  }

  var stopped = false;
  unawaited(cancelled.then((_) => stopped = true));
  await previous;
  try {
    if (stopped) return remoteUpscaleFailedGlitch;
    return await _uploadAndUpscale(request, cancelled, timeout, submitted);
  } finally {
    submitted();
  }
}

Future<int> _uploadAndUpscale(
  RemoteUpscaleRequestGlitch request,
  Future<void> cancelled,
  Duration timeout,
  void Function() submitted,
) async {
  final (source, target, _, mode, url, token, format, _) = request;
  final name = remoteUpscaleModeNameGlitch(mode);
  if (name == null) return -3;
  final file = File(source);
  final inputSize = await file.length();
  if (inputSize > remoteUpscaleMaxBytesGlitch) return -2;
  HttpClientRequest? pending;
  StreamSubscription<List<int>>? reading;
  final done = Completer<void>();
  Object? aborted;
  void abort(Object error) {
    aborted = error;
    pending?.abort(error);
    reading?.cancel();
    if (reading != null && !done.isCompleted) done.completeError(error);
  }

  final deadline = Timer(timeout, () => abort(const HttpException('timeout')));
  unawaited(cancelled.then((_) => abort(const HttpException('cancelled'))));
  try {
    final httpRequest = await _client.postUrl(
      remoteUpscaleEndpointGlitch(url, 'v1/upscale').replace(
        queryParameters: {
          'mode': name,
          if (name == 'janai') 'model_revision': janaiRevisionGlitch,
          'scale': '2',
          'format': format,
          'quality': '${remoteUpscaleQualityForGlitch(format)}',
        },
      ),
    );
    pending = httpRequest;
    if (aborted != null) {
      httpRequest.abort(aborted);
      return remoteUpscaleFailedGlitch;
    }
    httpRequest.headers.contentType = ContentType.binary;
    httpRequest.headers.set(HttpHeaders.acceptHeader, 'image/*');
    if (token.isNotEmpty) {
      httpRequest.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    httpRequest.contentLength = inputSize;
    await httpRequest.addStream(file.openRead(0, inputSize));
    await httpRequest.flush();
    final responseFuture = httpRequest.close();
    submitted();
    final response = await responseFuture;
    final bytes = BytesBuilder(copy: false);
    reading = response.listen(
      (chunk) {
        if (bytes.length + chunk.length > 64 * 1024 * 1024) {
          abort(const HttpException('too_large'));
          return;
        }
        bytes.add(chunk);
      },
      onError: done.completeError,
      onDone: done.complete,
      cancelOnError: true,
    );
    await done.future;
    if (response.statusCode != HttpStatus.ok) {
      return switch (_errorCode(utf8.decode(bytes.takeBytes()))) {
        'unsupported_mode' => -3,
        'too_large' => -2,
        _ => remoteUpscaleFailedGlitch,
      };
    }
    var output = target;
    if (name == 'janai') {
      final model = response.headers.value('x-resolved-model');
      if (response.headers.value('x-model-revision') != janaiRevisionGlitch ||
          model == null ||
          !janaiModelsGlitch.contains(model)) {
        return -3;
      }
      output = janaiOutputPathGlitch(target, model);
    }
    final image = bytes.takeBytes();
    if (image.isEmpty) return remoteUpscaleFailedGlitch;
    if (pngLooksBlackGlitch(image) == true) return remoteUpscaleFailedGlitch;
    final staged = File('$output.part');
    await staged.writeAsBytes(image, flush: true);
    await staged.rename(output);
    return 1;
  } catch (_) {
    return remoteUpscaleFailedGlitch;
  } finally {
    deadline.cancel();
  }
}

Future<String> _responseBody(HttpClientResponse response, int maxBytes) async {
  if (response.contentLength > maxBytes) {
    throw const HttpException('Response too large');
  }
  var size = 0;
  return response
      .map((chunk) {
        size += chunk.length;
        if (size > maxBytes) throw const HttpException('Response too large');
        return chunk;
      })
      .transform(utf8.decoder)
      .join();
}

String? _errorCode(String body) {
  try {
    final data = jsonDecode(body) as Map<String, dynamic>;
    final error = data['error'];
    return error is Map ? error['code'] as String? : null;
  } catch (_) {
    return null;
  }
}

typedef RemoteUpscaleHealthGlitch = ({
  String version,
  List<String> modes,
  int capacity,
  bool ocr,
});

Future<RemoteUpscaleHealthGlitch> remoteUpscaleHealthGlitch(
  String url,
  String token, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  final deadline = Timer(timeout, () => client.close(force: true));
  try {
    final request = await client.getUrl(
      remoteUpscaleEndpointGlitch(url, 'v1/health'),
    );
    if (token.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    final response = await request.close();
    final body = await _responseBody(response, 64 * 1024);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final data = jsonDecode(body) as Map<String, dynamic>;
    if (data['ok'] != true) throw const HttpException('not ok');
    return (
      version: data['version'] as String? ?? '',
      modes: (data['modes'] as List? ?? const []).cast<String>(),
      ocr: data['ocr'] == true,
      capacity: switch (data['max_concurrency']) {
        final int n when n > 0 => n,
        _ => switch (data['queue']) {
          {'capacity': final int n} when n > 0 => n,
          _ => 0,
        },
      },
    );
  } finally {
    deadline.cancel();
    client.close(force: true);
  }
}
