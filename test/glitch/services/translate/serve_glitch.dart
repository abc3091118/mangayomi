import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Future<HttpServer> serveGlitch(
  Future<void> Function(HttpRequest request) handler,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen(handler);
  return server;
}
