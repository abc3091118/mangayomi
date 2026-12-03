import 'dart:collection';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/glitch/modules/library/providers/library_stream_glitch.dart';

void main() {
  Manga manga(int id, {String name = 'n', int? lastRead, List<int>? bytes}) =>
      Manga(
          source: 's',
          author: '',
          artist: '',
          genre: const ['a'],
          imageUrl: 'u',
          lang: 'ko',
          link: '/$id',
          name: name,
          status: Status.ongoing,
          description: '',
          sourceId: 1,
          favorite: true,
          lastRead: lastRead,
        )
        ..id = id
        ..customCoverImage = bytes;

  Future<void> wait([int milliseconds = 150]) =>
      Future<void>.delayed(Duration(milliseconds: milliseconds));

  group('stabilizeLibraryStreamGlitch', () {
    late StreamController<List<Manga>> source;
    late List<List<Manga>> emissions;

    setUp(() {
      source = StreamController<List<Manga>>();
      emissions = [];
      addTearDown(source.close);
      stabilizeLibraryStreamGlitch(
        source.stream,
        debounce: const Duration(milliseconds: 40),
      ).listen(emissions.add);
    });

    test(
      'emits the first list at once and reuses unchanged instances',
      () async {
        final a = manga(1), b = manga(2);
        source.add([a, b]);
        await wait(0);
        expect(emissions, hasLength(1));
        expect(emissions.single, [a, b]);

        source.add([manga(1), manga(2)]);
        await wait();
        expect(emissions, hasLength(1));

        final b2 = manga(2, lastRead: 5);
        source.add([manga(1), b2]);
        await wait();
        expect(emissions, hasLength(2));
        expect(identical(emissions.last[0], a), isTrue);
        expect(identical(emissions.last[1], b2), isTrue);
      },
    );

    test('coalesces a burst into one emission and keeps the latest', () async {
      source.add([manga(1)]);
      await wait(0);
      for (var i = 1; i <= 5; i++) {
        source.add([manga(1, lastRead: i)]);
      }
      await wait(0);
      expect(emissions, hasLength(1));
      await wait();
      expect(emissions, hasLength(2));
      expect(emissions.last.single.lastRead, 5);
    });

    test('reverting a pending list cancels its stale emission', () async {
      source.add([]);
      await wait(0);
      source.add([manga(1)]);
      await wait(0);
      source.add([]);
      await wait();
      expect(emissions, hasLength(1));
      expect(emissions.last, isEmpty);
    });

    test('order, removal and addition are changes', () async {
      source.add([manga(1), manga(2)]);
      await wait(0);
      source.add([manga(2), manga(1)]);
      await wait();
      expect(emissions, hasLength(2));
      source.add([manga(2)]);
      await wait();
      expect(emissions, hasLength(3));
      source.add([manga(2), manga(3)]);
      await wait();
      expect(emissions, hasLength(4));
      expect(emissions.last.map((m) => m.id), [2, 3]);
    });
  });

  test('a burst only compares the final cover bytes', () async {
    final source = StreamController<List<Manga>>();
    final seen = <List<Manga>>[];
    final subscription = stabilizeLibraryStreamGlitch(source.stream)
        .listen(seen.add);
    source.add([manga(1, bytes: List.filled(10000, 1))]);
    await wait(0);
    final covers = List.generate(20, (_) => _CountingBytes(10000));
    for (final cover in covers) {
      source.add([manga(1, bytes: cover)]);
    }
    await source.close();
    await wait(0);
    expect(covers.take(19).every((cover) => cover.reads == 0), isTrue);
    expect(covers.last.reads, 10000);
    expect(seen, hasLength(1));
    await subscription.cancel();
  });

  test('continuous writes cannot postpone comparison indefinitely', () async {
    final source = StreamController<List<Manga>>();
    final seen = <List<Manga>>[];
    final subscription = stabilizeLibraryStreamGlitch(
      source.stream,
      debounce: const Duration(milliseconds: 30),
    ).listen(seen.add);
    source.add([manga(1)]);
    for (var i = 1; i < 15; i++) {
      source.add([manga(1, lastRead: i)]);
      await wait(10);
    }
    expect(seen.length, greaterThan(2));
    await source.close();
    await wait(0);
    expect(seen.last.single.lastRead, 14);
    await subscription.cancel();
  });

  test('library signature never serializes reading positions', () {
    final settings = Settings()..chapterPageIndexList = [_ThrowingPosition()];
    expect(
      librarySettingsSignatureGlitch(settings),
      librarySettingsSignatureGlitch(Settings()),
    );
    expect(() => settings.toJson(), throwsStateError);
  });

  test('source completion flushes the final pending list', () async {
    final values = await stabilizeLibraryStreamGlitch(
      Stream.fromIterable([
        <Manga>[],
        [manga(1)],
      ]),
    ).toList();
    expect(values.last.single.id, 1);
  });

  test('custom cover bytes are compared by full content', () {
    final bytes = List<int>.generate(50000, (i) => i % 251);
    final a = manga(1, bytes: bytes);
    expect(sameMangaGlitch(a, manga(1, bytes: List.of(bytes))), isTrue);
    final changed = List.of(bytes)..[1] = 7;
    expect(sameMangaGlitch(a, manga(1, bytes: changed)), isFalse);
    expect(sameMangaGlitch(a, manga(1, bytes: bytes.sublist(1))), isFalse);
    expect(sameMangaGlitch(a, manga(1)), isFalse);
    expect(sameMangaGlitch(manga(1), manga(1, name: 'other')), isFalse);
  });

  test('cancelling the listener cancels the source', () async {
    var cancelled = false;
    final source = StreamController<List<Manga>>(
      onCancel: () => cancelled = true,
    );
    addTearDown(source.close);
    final subscription = stabilizeLibraryStreamGlitch(source.stream)
        .listen((_) {});
    await Future<void>.delayed(Duration.zero);
    await subscription.cancel();
    expect(cancelled, isTrue);
  });

  group('stabilizeSettingsStreamGlitch', () {
    test('drops emissions that only change churn fields', () async {
      final source = StreamController<Settings>();
      addTearDown(source.close);
      final seen = <Settings>[];
      stabilizeSettingsStreamGlitch(source.stream).listen(seen.add);
      source.add(Settings());
      source.add(
        Settings()
          ..chapterPageIndexList = [ChapterPageIndex(chapterId: 1, index: 3)]
          ..userAgent = 'ua'
          ..updatedAt = 5,
      );
      await Future<void>.delayed(Duration.zero);
      expect(seen, hasLength(1));

      source.add(Settings()..libraryShowLanguage = true);
      await Future<void>.delayed(Duration.zero);
      expect(seen, hasLength(2));
      expect(seen.last.libraryShowLanguage, isTrue);

      source.add(
        Settings()
          ..libraryShowLanguage = true
          ..filterScanlatorList = [
            FilterScanlator(mangaId: 1, scanlators: ['x']),
          ],
      );
      await Future<void>.delayed(Duration.zero);
      expect(seen, hasLength(3));
    });

    test('every churn key exists in the settings JSON', () {
      final json = Settings().toJson();
      for (final key in librarySettingsChurnKeysGlitch) {
        expect(json.containsKey(key), isTrue, reason: key);
      }
    });
  });
}

class _CountingBytes extends ListBase<int> {
  _CountingBytes(this.length);
  int reads = 0;
  @override
  int length;
  @override
  int operator [](int index) {
    reads++;
    return 1;
  }

  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('read only');
}

class _ThrowingPosition extends ChapterPageIndex {
  @override
  Map<String, dynamic> toJson() => throw StateError('must not serialize');
}
