import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:path_provider/path_provider.dart';

class NovelDefaultsConfigGlitch {
  const NovelDefaultsConfigGlitch({
    this.ltrByDefault = false,
    this.navigationLayout = 0,
    this.tappingInversion = 0,
    this.showNavigationOverlayOnStart = false,
    this.skipChapterPage = false,
  });

  final bool ltrByDefault;
  final int navigationLayout;
  final int tappingInversion;
  final bool showNavigationOverlayOnStart;
  final bool skipChapterPage;

  static const defaults = NovelDefaultsConfigGlitch();

  factory NovelDefaultsConfigGlitch.fromJson(Map<String, dynamic> json) =>
      NovelDefaultsConfigGlitch(
        ltrByDefault: json['ltr_by_default'] == true,
        showNavigationOverlayOnStart:
            json['show_navigation_overlay_on_start'] == true,
        skipChapterPage: json['skip_chapter_page'] == true,
        navigationLayout: switch (json['navigation_layout']) {
          int value when value >= 0 && value <= 6 && value != 5 => value,
          _ => 0,
        },
        tappingInversion: switch (json['tapping_inversion']) {
          int value when value >= 0 && value <= 3 => value,
          _ => 0,
        },
      );

  Map<String, dynamic> toJson() => {
    'ltr_by_default': ltrByDefault,
    'navigation_layout': navigationLayout,
    'tapping_inversion': tappingInversion,
    'show_navigation_overlay_on_start': showNavigationOverlayOnStart,
    'skip_chapter_page': skipChapterPage,
  };

  NovelDefaultsConfigGlitch copyWith({
    bool? ltrByDefault,
    int? navigationLayout,
    int? tappingInversion,
    bool? showNavigationOverlayOnStart,
    bool? skipChapterPage,
  }) => NovelDefaultsConfigGlitch(
    ltrByDefault: ltrByDefault ?? this.ltrByDefault,
    navigationLayout: navigationLayout ?? this.navigationLayout,
    tappingInversion: tappingInversion ?? this.tappingInversion,
    showNavigationOverlayOnStart:
        showNavigationOverlayOnStart ?? this.showNavigationOverlayOnStart,
    skipChapterPage: skipChapterPage ?? this.skipChapterPage,
  );

  ReaderMode get readerMode =>
      ltrByDefault ? ReaderMode.ltr : ReaderMode.verticalContinuous;

  @override
  bool operator ==(Object other) =>
      other is NovelDefaultsConfigGlitch &&
      other.ltrByDefault == ltrByDefault &&
      other.navigationLayout == navigationLayout &&
      other.tappingInversion == tappingInversion &&
      other.showNavigationOverlayOnStart == showNavigationOverlayOnStart &&
      other.skipChapterPage == skipChapterPage;

  @override
  int get hashCode => Object.hash(
    ltrByDefault,
    navigationLayout,
    tappingInversion,
    showNavigationOverlayOnStart,
    skipChapterPage,
  );
}

class NovelDefaultsStoreGlitch {
  NovelDefaultsStoreGlitch(this.directory);

  final Future<Directory> Function() directory;
  static const fileName = 'glitch_novel_defaults.json';

  Future<File> _file() async =>
      File('${(await directory()).path}${Platform.pathSeparator}$fileName');

  Future<NovelDefaultsConfigGlitch> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return NovelDefaultsConfigGlitch.defaults;
      final json = jsonDecode(await file.readAsString());
      return NovelDefaultsConfigGlitch.fromJson(json as Map<String, dynamic>);
    } catch (e) {
      AppLogger.log(
        'Novel defaults: could not read config, using defaults: $e',
        logLevel: LogLevel.warning,
      );
      return NovelDefaultsConfigGlitch.defaults;
    }
  }

  Future<void> save(NovelDefaultsConfigGlitch config) async {
    final file = await _file();
    await writeJsonFileGlitch(file, config.toJson());
  }
}

class NovelDefaultsGlitch {
  NovelDefaultsGlitch._();

  static NovelDefaultsConfigGlitch current = NovelDefaultsConfigGlitch.defaults;
  static Future<void>? _loading;

  static Future<void> load([NovelDefaultsStoreGlitch? store]) => _loading ??=
      (store ?? NovelDefaultsStoreGlitch(getApplicationSupportDirectory))
          .load()
          .then((config) => current = config);
}

ReaderMode novelDefaultReaderModeGlitch() =>
    NovelDefaultsGlitch.current.readerMode;

class NovelDefaultsNotifierGlitch extends Notifier<NovelDefaultsConfigGlitch> {
  NovelDefaultsNotifierGlitch([NovelDefaultsStoreGlitch? store])
    : _store =
          store ?? NovelDefaultsStoreGlitch(getApplicationSupportDirectory);

  final NovelDefaultsStoreGlitch _store;
  Future<void>? _loaded;
  final _writes = DbWriteQueue();

  @override
  NovelDefaultsConfigGlitch build() {
    _loaded = _store.load().then((config) {
      NovelDefaultsGlitch.current = config;
      if (ref.mounted) state = config;
    });
    return NovelDefaultsGlitch.current;
  }

  Future<void> get ready => _loaded ?? Future.value();

  Future<void> setLtrByDefault(bool value) =>
      _update((current) => current.copyWith(ltrByDefault: value));

  Future<void> setShowNavigationOverlayOnStart(bool value) => _update(
    (current) => current.copyWith(showNavigationOverlayOnStart: value),
  );

  Future<void> setSkipChapterPage(bool value) =>
      _update((current) => current.copyWith(skipChapterPage: value));

  Future<void> setNavigationLayout(int value) {
    RangeError.checkValueInInterval(value, 0, 6, 'navigationLayout');
    if (value == 5) throw ArgumentError.value(value, 'navigationLayout');
    return _update((current) => current.copyWith(navigationLayout: value));
  }

  Future<void> setTappingInversion(int value) {
    RangeError.checkValueInInterval(value, 0, 3, 'tappingInversion');
    return _update((current) => current.copyWith(tappingInversion: value));
  }

  Future<void> _update(
    NovelDefaultsConfigGlitch Function(NovelDefaultsConfigGlitch) change,
  ) async {
    final result = _writes.run(() async {
      await ready;
      final config = change(state);
      await _store.save(config);
      NovelDefaultsGlitch.current = config;
      if (ref.mounted) state = config;
    });
    await result;
  }
}

final novelDefaultsGlitchProvider =
    NotifierProvider<NovelDefaultsNotifierGlitch, NovelDefaultsConfigGlitch>(
      NovelDefaultsNotifierGlitch.new,
    );
