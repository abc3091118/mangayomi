import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/novel/tts/flutter_tts_glitch.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');
  late List<String> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return 1;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('stop before any speak never reaches the platform', () async {
    final tts = FlutterTtsGlitch();
    await tts.awaitSpeakCompletion(true);
    expect(await tts.stop(), 1);
    expect(calls, ['awaitSpeakCompletion']);
  });

  test('stop after a speak is forwarded', () async {
    final tts = FlutterTtsGlitch();
    await tts.speak('a');
    await tts.stop();
    expect(calls, ['speak', 'stop']);
  });
}
