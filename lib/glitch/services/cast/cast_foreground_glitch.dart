import 'dart:ui';

import 'package:mangayomi/services/background_work/background_work.dart';
import 'package:mangayomi/services/background_work/foreground_service.dart';

class ForegroundHoldGlitch {
  ForegroundHoldGlitch._();

  static final _holders = <String>{};

  static void acquire(String holder) => _holders.add(holder);

  static bool release(String holder) {
    _holders.remove(holder);
    return _holders.isNotEmpty;
  }

  static bool get held => _holders.isNotEmpty;
}

class CastForegroundGlitch {
  CastForegroundGlitch._();

  static const holder = 'cast';

  static void start(String title) {
    if (!ForegroundService.isSupported) return;
    ForegroundHoldGlitch.acquire(holder);
    final ko = PlatformDispatcher.instance.locale.languageCode == 'ko';
    ForegroundService.start(
      channelName: ko ? '백그라운드 작업' : 'Background work',
      title: ko ? '전송 중' : 'Casting',
      text: title,
      buttons: const [],
      callback: backgroundWorkTaskCallback,
    );
  }

  static void stop() {
    if (!ForegroundService.isSupported) return;
    if (ForegroundHoldGlitch.release(holder)) return;
    ForegroundService.stop();
  }
}
