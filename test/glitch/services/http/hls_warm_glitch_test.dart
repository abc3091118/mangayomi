import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/http/hls_proxy.dart';

void main() {
  test('playlist and key are fetched once before the player asks', () async {
    final hits = <String, int>{};
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      hits.update(request.uri.path, (n) => n + 1, ifAbsent: () => 1);
      if (request.uri.path.endsWith('.m3u8')) {
        request.response.write(
          '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="key.bin"\n'
          '#EXTINF:4,\nseg0.ts\n#EXTINF:4,\nseg1.ts\n#EXT-X-ENDLIST\n',
        );
      } else if (request.uri.path.endsWith('key.bin')) {
        request.response.add(List<int>.generate(16, (i) => i));
      } else {
        request.response.add(List<int>.filled(8, 7));
      }
      await request.response.close();
    });
    final local = await HlsProxyService.instance.createUrl(
      'http://127.0.0.1:${upstream.port}/media.m3u8',
      {},
    );
    for (var i = 0; i < 40 && hits['/key.bin'] != 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(hits['/media.m3u8'], 1);
    expect(hits['/key.bin'], 1);

    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    Future<HttpClientResponse> get(String url) async =>
        (await client.getUrl(Uri.parse(url))).close();
    final playlist = await utf8.decoder.bind(await get(local)).join();
    expect(hits['/media.m3u8'], 1);
    final keyUrl = RegExp(r'URI="([^"]+)"').firstMatch(playlist)!.group(1)!;
    final key = await (await get(keyUrl))
        .fold<List<int>>([], (a, b) => a..addAll(b));
    expect(key, List<int>.generate(16, (i) => i));
    expect(hits['/key.bin'], 1);

    await (await get(local)).drain<void>();
    expect(hits['/media.m3u8'], 2);
  });
}
