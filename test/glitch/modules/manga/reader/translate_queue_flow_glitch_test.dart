import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/manga/reader/page_translate_overlay_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/translate_prefetch_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/translate_status_glitch.dart';
import 'package:mangayomi/glitch/services/translate/ai_api_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_client_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';
import 'package:mangayomi/modules/manga/reader/subsampling_scale_image_view/subsampling_scale_image_view.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/services/reader/u_chap_data_preload.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shiori/shiori.dart';

import '../../../services/translate/device_ocr_fake_glitch.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';
  @override
  Future<String?> getApplicationCachePath() async => '$path/cache';
  @override
  Future<String?> getTemporaryPath() async => '$path/tmp';
}

class _Setting extends PageTranslateNotifierGlitch {
  _Setting(this.value);
  final PageTranslateSettingGlitch value;
  @override
  Future<PageTranslateSettingGlitch> build() async => value;
}

class _Crop extends CropBordersState {
  @override
  bool build() => false;
}

class _Controller extends SubsamplingScaleImageViewController {
  @override
  bool get isReady => true;
  @override
  Size get imageSize => const Size(400, 600);
  @override
  double get scale => 1;
  @override
  Offset get translation => Offset.zero;
}

class _Server {
  _Server(this.ocrGates);
  final Map<int, Completer<void>> ocrGates;
  final ocrOrder = <String>[];
  final translated = <String>[];
  final failOnce = <String>{};
  var ocrInFlight = 0, ocrMaxInFlight = 0;

  Future<void> handle(HttpRequest request) async {
    final body = jsonDecode(await utf8.decoder.bind(request).join());
    final response = request.response..headers.contentType = ContentType.json;
    String segments(List<String> texts) => jsonEncode({
      'segments': [
        for (var i = 0; i < texts.length; i++)
          {'id': i, 'text': 't-${texts[i]}'},
      ],
    });
    List<String> prompted(String user) => [
      for (final m in RegExp(r'"text":"(p\d+)"').allMatches(user)) m.group(1)!,
    ];
    void translate(List<String> texts, Object Function(List<String>) reply) {
      translated.add(texts.join(','));
      if (texts.any(failOnce.remove)) {
        response.statusCode = HttpStatus.internalServerError;
      } else {
        response.write(jsonEncode(reply(texts)));
      }
    }

    switch (request.uri.path) {
      case '/v1/ocr/page':
        final page = body['page'] as int;
        ocrOrder.add('p$page');
        ocrInFlight++;
        ocrMaxInFlight = max(ocrMaxInFlight, ocrInFlight);
        await ocrGates[page]?.future;
        ocrInFlight--;
        response.write(
          jsonEncode({
            'blocks': [
              {
                'rect': [.1, .1, .2, .3],
                'text': 'p$page',
              },
            ],
          }),
        );
      case '/v1/translate/manga':
        translate(
          (body['texts'] as List).cast<String>(),
          (texts) => {
            'texts': [for (final t in texts) 't-$t'],
          },
        );
      case '/v1/responses':
        translate(
          prompted(body['input'][1]['content'] as String),
          (texts) => {
            'status': 'completed',
            'output': [
              {
                'type': 'message',
                'content': [
                  {'type': 'output_text', 'text': segments(texts)},
                ],
              },
            ],
          },
        );
      case '/v1/messages':
        translate(
          prompted(body['messages'][0]['content'] as String),
          (texts) => {
            'stop_reason': 'end_turn',
            'content': [
              {'type': 'text', 'text': segments(texts)},
            ],
          },
        );
      default:
        response.statusCode = HttpStatus.notFound;
    }
    try {
      await response.close();
    } catch (_) {}
  }
}

void main() {
  late Directory directory;
  late PathProviderPlatform previousPaths;
  late RemoteUpscaleConfigGlitch previousConfig;
  late HttpOverrides? previousHttp;
  late Map<String, Uri> endpoints;
  late HttpServer server;
  late _Server fake;
  late DeviceOcrFakeGlitch device;
  late WidgetTester tester;
  const channel = MethodChannel('glitch/page_translate');
  late Map<int, Completer<void>> platformGates;
  late List<String> platformOrder, platformTranslated;

  UChapDataPreload page(int i) => UChapDataPreload(
    null,
    null,
    null,
    true,
    null,
    i,
    null,
    i,
    localImagePath: '${directory.path}/p$i.png',
  );

  Future<void> tick() async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }

  Future<void> until(bool Function() done, {int limit = 1000}) async {
    for (var i = 0; i < limit && !done(); i++) {
      await tick();
    }
    expect(done(), isTrue);
  }

  Color currentDot() => tester
      .widget<ShioriStatusDot>(
        find.byKey(const ValueKey('translate-current-stage')),
      )
      .color;

  Future<void> pumpOverlay(
    PageTranslateSettingGlitch setting,
    Widget overlay,
  ) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        pageTranslateProviderGlitch.overrideWith(() => _Setting(setting)),
        cropBordersStateProvider.overrideWith(_Crop.new),
      ],
      child: MaterialApp(builder: BotToastInit(), home: overlay),
    ),
  );

  Future<void> cleanup() async {
    for (final gate in [...fake.ocrGates.values, ...device.gates.values]) {
      if (!gate.isCompleted) gate.complete();
    }
    for (final gate in platformGates.values) {
      if (!gate.isCompleted) gate.complete();
    }
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    );
    pageTranslatePlatformGlitch =
        Platform.isIOS || Platform.isMacOS || Platform.isAndroid;
    await server.close(force: true);
    await device.uninstall();
    assistantClientResetGlitch();
    aiApiEndpointsGlitch = endpoints;
    aiApiPresetKeyGlitch(null);
    PathProviderPlatform.instance = previousPaths;
    RemoteUpscaleConfigStoreGlitch.current = previousConfig;
    HttpOverrides.global = previousHttp;
    translateForegroundGlitch.value = 0;
    translateQueueStatusGlitch.value = const [];
    directory.deleteSync(recursive: true);
  }

  Future<void> prepare() async {
    directory = Directory.systemTemp.createTempSync('translate-queue');
    for (var i = 0; i < 4; i++) {
      File('${directory.path}/p$i.png').writeAsBytesSync([i + 1]);
    }
    previousPaths = PathProviderPlatform.instance;
    previousConfig = RemoteUpscaleConfigStoreGlitch.current;
    previousHttp = HttpOverrides.current;
    endpoints = {...aiApiEndpointsGlitch};
    HttpOverrides.global = null;
    PathProviderPlatform.instance = _Paths(directory.path);
    fake = _Server({});
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => unawaited(fake.handle(request)));
    final base = 'http://127.0.0.1:${server.port}';
    RemoteUpscaleConfigStoreGlitch.current = RemoteUpscaleConfigGlitch(
      url: base,
    );
    for (final provider in ['openai', 'claude']) {
      aiApiEndpointsGlitch[provider] = Uri.parse('$base/v1/');
      aiApiPresetKeyGlitch(provider, 'sk-test');
    }
    await tester.runAsync(() async {
      device = await DeviceOcrFakeGlitch.install();
      await Zone.root.run(aiApiSettingGlitch.load);
    });
    pageTranslatePlatformGlitch = true;
    platformGates = {};
    platformOrder = [];
    platformTranslated = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      switch (call.method) {
        case 'supported':
          return true;
        case 'recognize':
          final page = RegExp(r'p(\d+)\.png$')
              .firstMatch(call.arguments['source'] as String)!
              .group(1)!;
          platformOrder.add('p$page');
          await platformGates[int.parse(page)]?.future;
          return [
            {'x': .1, 'y': .1, 'w': .2, 'h': .1, 'text': 'p$page'},
          ];
        case 'translate':
          final texts = (call.arguments['texts'] as List).cast<String>();
          platformTranslated.add(texts.join(','));
          return [for (final t in texts) 't-$t'];
        default:
          return null;
      }
    });
    translateForegroundGlitch.value = 0;
    addTearDown(cleanup);
  }

  void gate(String ocr, int i) => switch (ocr) {
    PageTranslateSettingGlitch.ocrDevice =>
      device.gates['p$i.png'] = Completer<void>(),
    PageTranslateSettingGlitch.ocrPlatform =>
      platformGates[i] = Completer<void>(),
    _ => fake.ocrGates[i] = Completer<void>(),
  };
  void release(String ocr, int i) => switch (ocr) {
    PageTranslateSettingGlitch.ocrDevice => device.gates['p$i.png']!.complete(),
    PageTranslateSettingGlitch.ocrPlatform => platformGates[i]!.complete(),
    _ => fake.ocrGates[i]!.complete(),
  };
  List<String> ocrOrder(String ocr) => switch (ocr) {
    PageTranslateSettingGlitch.ocrDevice => [
      for (final name in device.detected) name.split('.').first,
    ],
    PageTranslateSettingGlitch.ocrPlatform => platformOrder,
    _ => fake.ocrOrder,
  };
  const ocrs = [
    PageTranslateSettingGlitch.ocrPlatform,
    'assistant:nova',
    PageTranslateSettingGlitch.ocrDevice,
  ];

  for (final ocr in ocrs) {
    for (final translator in ['assistant', 'openai', 'claude']) {
      final onDevice = ocr == PageTranslateSettingGlitch.ocrDevice;
      final onPhone = ocr != 'assistant:nova';
      testWidgets(
        'the queue waits for the visible page, runs one page at a time, '
        'moves past a failure, serves the cache and cancels ($ocr, $translator)',
        (t) async {
          tester = t;
          await prepare();
          final setting = PageTranslateSettingGlitch(
            enabled: true,
            source: 'ja',
            target: 'ko',
            ocr: ocr,
            translator: translator,
          );
          fake.failOnce.add('p1');
          final queue = TranslatePrefetchGlitch();
          addTearDown(queue.reset);
          final stages = translateQueueStatusGlitch;

          gate(ocr, 0);
          await pumpOverlay(
            setting,
            PageTranslateOverlayGlitch(
              data: page(0),
              image: FileImage(File('${directory.path}/p0.png')),
              controller: _Controller(),
            ),
          );
          await until(() => ocrOrder(ocr).isNotEmpty);
          expect(ocrOrder(ocr), ['p0']);
          expect(translateForegroundGlitch.value, 1);
          expect(currentDot(), Colors.lightBlueAccent);

          queue.configure(
            amount: 2,
            setting: setting,
            locale: const Locale('ko'),
            start: 0,
          );
          if (onDevice) await until(() => device.calls.contains('load'));
          for (final i in [1, 2]) {
            queue.maybeAdd(
              index: i,
              startIdx: 0,
              path: '${directory.path}/p$i.png',
              page: page(i),
            );
          }
          for (var i = 0; i < 5; i++) {
            await tick();
          }
          expect(ocrOrder(ocr), ['p0'], reason: 'the visible page goes first');
          expect(stages.value, [
            TranslateStageGlitch.waiting,
            TranslateStageGlitch.waiting,
          ]);

          gate(ocr, 1);
          release(ocr, 0);
          await until(() => currentDot() == Colors.greenAccent);
          expect(translateForegroundGlitch.value, 0);
          await until(() => ocrOrder(ocr).length == 2);
          expect(ocrOrder(ocr), ['p0', 'p1']);
          await until(
            () => stages.value.first == TranslateStageGlitch.recognizing,
          );
          release(ocr, 1);
          await until(
            () => listEquals(stages.value, [
              TranslateStageGlitch.failed,
              TranslateStageGlitch.ready,
            ]),
          );
          expect(ocrOrder(ocr), ['p0', 'p1', 'p2']);
          expect(fake.translated, ['p0', 'p1', 'p2']);
          expect(device.interleaved, 0);
          expect(fake.ocrMaxInFlight, lessThanOrEqualTo(1));
          if (!onDevice) expect(device.calls, isEmpty);

          queue.configure(
            amount: 2,
            setting: setting,
            locale: const Locale('ko'),
            start: 0,
          );
          for (final i in [1, 2]) {
            queue.maybeAdd(
              index: i,
              startIdx: 0,
              path: '${directory.path}/p$i.png',
              page: page(i),
            );
          }
          await until(
            () => listEquals(stages.value, [
              TranslateStageGlitch.ready,
              TranslateStageGlitch.ready,
            ]),
          );
          expect(fake.translated, ['p0', 'p1', 'p2', 'p1']);
          expect(
            ocrOrder(ocr),
            onPhone ? ['p0', 'p1', 'p2'] : ['p0', 'p1', 'p2', 'p1'],
            reason:
                'device OCR is cached on the phone, assistant OCR on the host',
          );
          expect(platformTranslated, isEmpty);

          gate(ocr, 3);
          final seen = <List<TranslateStageGlitch>>[];
          void record() => seen.add(stages.value);
          stages.addListener(record);
          addTearDown(() => stages.removeListener(record));
          queue.configure(
            amount: 2,
            setting: setting,
            locale: const Locale('ko'),
            start: 1,
          );
          for (final i in [2, 3]) {
            queue.maybeAdd(
              index: i,
              startIdx: 1,
              path: '${directory.path}/p$i.png',
              page: page(i),
            );
          }
          await until(
            () => listEquals(stages.value, [
              TranslateStageGlitch.ready,
              TranslateStageGlitch.recognizing,
            ]),
          );
          expect(
            seen.where((s) => s.isNotEmpty).map((s) => s.first),
            everyElement(TranslateStageGlitch.ready),
            reason: 'turning the page keeps page 2 done',
          );
          queue.reset();
          await tick();
          expect(stages.value, isEmpty);
          release(ocr, 3);
          for (var i = 0; i < 10; i++) {
            await tick();
          }
          expect(fake.translated, ['p0', 'p1', 'p2', 'p1']);
          await tester.pumpWidget(const SizedBox());
          await tick();
        },
      );
    }
  }

  for (final ocr in ocrs) {
    testWidgets(
      'the Default translator translates the visible page on the device '
      'channel and leaves the translate-ahead queue empty ($ocr)',
      (t) async {
        tester = t;
        await prepare();
        final setting = PageTranslateSettingGlitch(
          enabled: true,
          source: 'ja',
          target: const ['ko', 'en', 'es'][ocrs.indexOf(ocr)],
          ocr: ocr,
          translator: PageTranslateSettingGlitch.translatorPlatform,
        );
        final queue = TranslatePrefetchGlitch();
        addTearDown(queue.reset);
        gate(ocr, 0);
        await pumpOverlay(
          setting,
          PageTranslateOverlayGlitch(
            data: page(0),
            image: FileImage(File('${directory.path}/p0.png')),
            controller: _Controller(),
          ),
        );
        await until(() => ocrOrder(ocr).isNotEmpty);
        expect(currentDot(), Colors.lightBlueAccent);
        queue.configure(
          amount: 2,
          setting: setting,
          locale: const Locale('ko'),
          start: 0,
        );
        expect(queue.active, isFalse);
        for (final i in [1, 2]) {
          queue.maybeAdd(
            index: i,
            startIdx: 0,
            path: '${directory.path}/p$i.png',
            page: page(i),
          );
        }
        release(ocr, 0);
        await until(() => currentDot() == Colors.greenAccent);
        for (var i = 0; i < 5; i++) {
          await tick();
        }
        expect(translateQueueStatusGlitch.value, isEmpty);
        expect(ocrOrder(ocr), ['p0']);
        expect(platformTranslated, ['p0']);
        expect(fake.translated, isEmpty);
        await tester.pumpWidget(const SizedBox());
        await tick();
      },
    );
  }

  testWidgets('leaving a page before its request is sent releases the queue', (
    t,
  ) async {
    tester = t;
    await prepare();
    const setting = PageTranslateSettingGlitch(
      enabled: true,
      source: 'ja',
      target: 'ko',
      translator: 'openai',
    );
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pageTranslateProviderGlitch.overrideWith(() => _Setting(setting)),
          cropBordersStateProvider.overrideWith(_Crop.new),
          pageTranslateSupportedProviderGlitch.overrideWith(
            (ref) => Completer<bool>().future,
          ),
        ],
        child: MaterialApp(
          builder: BotToastInit(),
          home: ValueListenableBuilder(
            valueListenable: visible,
            builder: (context, value, child) => PageTranslateOverlayGlitch(
              data: page(0),
              image: FileImage(File('${directory.path}/p0.png')),
              visible: value,
              controller: _Controller(),
            ),
          ),
        ),
      ),
    );
    await tick();
    expect(translateForegroundGlitch.value, 1);
    visible.value = false;
    await tick();
    expect(translateForegroundGlitch.value, 0);
    await tester.pumpWidget(const SizedBox());
    await tick();
  });

  testWidgets('a device model that fails to load shows a short toast', (
    t,
  ) async {
    tester = t;
    await prepare();
    device.loadError = 'Failed to build the model execution plan';
    await pumpOverlay(
      const PageTranslateSettingGlitch(
        enabled: true,
        source: 'ja',
        target: 'ko',
        ocr: PageTranslateSettingGlitch.ocrDevice,
        translator: 'openai',
      ),
      PageTranslateOverlayGlitch(
        data: page(0),
        image: FileImage(File('${directory.path}/p0.png')),
        visible: true,
        controller: _Controller(),
      ),
    );
    await until(
      () => find
          .textContaining('text recognition model could not be loaded')
          .evaluate()
          .isNotEmpty,
    );
    expect(find.textContaining('execution plan'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tick();
  });
}
