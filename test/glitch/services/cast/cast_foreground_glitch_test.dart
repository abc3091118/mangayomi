import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/services/cast/cast_foreground_glitch.dart';

void main() {
  tearDown(() {
    ForegroundHoldGlitch.release('cast');
    ForegroundHoldGlitch.release('work');
  });

  test('the service stays up while any holder remains', () {
    ForegroundHoldGlitch.acquire('work');
    ForegroundHoldGlitch.acquire('cast');
    expect(ForegroundHoldGlitch.release('work'), isTrue);
    expect(ForegroundHoldGlitch.held, isTrue);
    expect(ForegroundHoldGlitch.release('cast'), isFalse);
    expect(ForegroundHoldGlitch.held, isFalse);
  });

  test('releasing a holder that never acquired changes nothing', () {
    ForegroundHoldGlitch.acquire('cast');
    expect(ForegroundHoldGlitch.release('work'), isTrue);
    expect(ForegroundHoldGlitch.release('cast'), isFalse);
    expect(ForegroundHoldGlitch.release('cast'), isFalse);
  });
}
