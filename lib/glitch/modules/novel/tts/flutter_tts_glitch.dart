import 'package:flutter_tts/flutter_tts.dart';

class FlutterTtsGlitch extends FlutterTts {
  bool _spokeGlitch = false;

  @override
  Future<dynamic> speak(String text, {bool focus = false}) {
    _spokeGlitch = true;
    return super.speak(text, focus: focus);
  }

  @override
  Future<dynamic> stop() async => _spokeGlitch ? await super.stop() : 1;
}
