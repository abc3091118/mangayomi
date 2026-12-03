import 'dart:io';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/repositories/novel_translation_store_glitch.dart';

void main() {
  late Directory dir;
  late NovelTranslationStoreGlitch store;
  const job = NovelTranslationJobGlitch(
    chapterId: 1,
    mangaId: 2,
    identity: 'source/series/chapter',
    source: 'ja',
    target: 'ko',
  );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('novel-translation-');
    store = NovelTranslationStoreGlitch(() async => dir);
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });
  test(
    'saved translation survives restart and rejects changed text and language',
    () async {
      await store.save(job, '<p>original</p>', '<p>translated</p>');
      final reopened = NovelTranslationStoreGlitch(() async => dir);
      expect(await reopened.read(job, '<p>original</p>'), '<p>translated</p>');
      expect(await reopened.read(job, '<p>edited</p>'), isNull);
      const other = NovelTranslationJobGlitch(
        chapterId: 1,
        mangaId: 2,
        identity: 'source/series/chapter',
        source: 'ja',
        target: 'en',
      );
      expect(await reopened.read(other, '<p>original</p>'), isNull);
      await reopened.remove(job);
      expect(await reopened.contains(job), isFalse);
    },
  );
  test('queue preserves failures and completion but resumes interrupted running jobs', () async {
    await store.saveQueue([
      job.withError(null, running: true),
      const NovelTranslationJobGlitch(
        chapterId: 3,
        mangaId: 2,
        identity: 'other',
        source: 'ja',
        target: 'ko',
        error: 'timeout',
      ),
      const NovelTranslationJobGlitch(
        chapterId: 4,
        mangaId: 2,
        identity: 'done',
        source: 'ja',
        target: 'ko',
        finished: true,
      ),
    ]);
    final reopened = await NovelTranslationStoreGlitch(() async => dir)
        .loadQueue();
    expect(reopened.first.running, isFalse);
    expect(reopened.first.finished, isFalse);
    expect(reopened[1].error, 'timeout');
    expect(reopened.last.finished, isTrue);
    final newer = NovelTranslationJobGlitch.fromJson({
      ...job.toJson(),
      'generation': 42,
    });
    expect(newer.sameTask(job), isFalse);
    expect(newer.key, job.key);
    expect(newer.withError('retry').generation, 42);
  });

  test('chapter, series and global clears invalidate only their scope and preserve queue metadata', () async {
    final variants = [
      job,
      NovelTranslationJobGlitch.fromJson({...job.toJson(), 'target': 'en'}),
      NovelTranslationJobGlitch.fromJson({...job.toJson(), 'chapter': 3}),
      NovelTranslationJobGlitch.fromJson({...job.toJson(), 'manga': 4}),
    ];
    for (final value in variants) {
      await store.save(value, 'original', 'translated');
    }
    await store.saveQueue([job.withError('cancelled', finished: true)]);
    final old = store.version(2, 1);
    await store.removeChapter(2, 1);
    expect(await store.contains(variants[0]), isFalse);
    expect(await store.contains(variants[1]), isFalse);
    expect(await store.contains(variants[2]), isTrue);
    expect(
      await store.save(job, 'original', 'late', expectedVersion: old),
      isFalse,
    );
    await store.clear(mangaId: 2);
    expect(await store.contains(variants[2]), isFalse);
    expect(await store.contains(variants[3]), isTrue);
    final otherVersion = store.version(4, 1);
    await store.clear();
    expect(await store.contains(variants[3]), isFalse);
    expect(
      await store.save(
        variants[3],
        'original',
        'late',
        expectedVersion: otherVersion,
      ),
      isFalse,
    );
    expect((await store.loadQueue()).single.error, 'cancelled');
    expect(await store.save(job, 'original', 'fresh'), isTrue);
    expect(await store.read(job, 'original'), 'fresh');
  });

  test(
    'a clear racing a write removes the file and rejects its late completion',
    () async {
      final started = Completer<void>(), release = Completer<void>();
      final delayed = NovelTranslationStoreGlitch(() async {
        if (!started.isCompleted) {
          started.complete();
          await release.future;
        }
        return dir;
      });
      final saving = delayed.save(job, 'original', 'late');
      await started.future;
      final clearing = delayed.clear(mangaId: job.mangaId);
      release.complete();
      expect(await saving, isFalse);
      await clearing;
      expect(await delayed.contains(job), isFalse);
    },
  );
}
