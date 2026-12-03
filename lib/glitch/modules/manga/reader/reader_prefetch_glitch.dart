part of '../../../../modules/manga/reader/reader_view.dart';

extension _ReaderPrefetchGlitch on _MangaChapterPageGalleryState {
  Future<void> _prefetchPagesInOrderGlitch() async {
    // GLITCH
    final upscaleMode = _upscalePrefetchGlitch.beginSession(
      ref,
      chapter.mangaId,
    );
    final sessionId = ++_prefetchSessionIdGlitch;
    if (pages.isEmpty) return;
    final actualIdx = pageViewToActualIndexSync(_currentIndex ?? 0);
    final startIdx = actualIdx.clamp(0, pages.length - 1);
    _upscalePrefetchGlitch.prepareQueue(pages, startIdx, upscaleMode); // GLITCH
    _translatePrefetchGlitch.beginSession(ref, startIdx, chapter.mangaId);

    final preloadAmount = ref.read(pagePreloadAmountStateProvider);
    // GLITCH
    final ahead = _translatePrefetchGlitch.aheadFor(
      _upscalePrefetchGlitch.aheadFor(preloadAmount, upscaleMode),
    );
    final forwardLimit = (startIdx + ahead).clamp(0, pages.length - 1);
    final backwardLimit = (startIdx - max<int>(2, preloadAmount)).clamp(
      0,
      pages.length - 1,
    ); // GLITCH

    final indices = _previousChapterGlitch.prefetchIndices(
      startIdx,
      forwardLimit,
      backwardLimit,
    ); // GLITCH

    final queue = indices.iterator;

    Future<void> worker() async {
      while (queue.moveNext()) {
        if (sessionId != _prefetchSessionIdGlitch || !mounted) return;
        final i = queue.current;
        if (i >= pages.length) continue;
        final page = pages[i];
        if (page.isTransitionPage) {
          _translatePrefetchGlitch.skip(i, startIdx: startIdx);
          continue;
        }
        try {
          if (page.resolvedFilePath == null) {
            final path = await page.getLocalFilePath;
            if (path != null) {
              page.resolvedFilePath = path;
            }
          }

          final provider = page.getImageProvider(ref, true);
          if (provider is CustomExtendedNetworkImageProvider) {
            // GLITCH
            final file = await loadImageFileGlitch(provider);
            if (mounted &&
                sessionId == _prefetchSessionIdGlitch &&
                file != null) {
              page.resolvedFilePath = file.path;
            }
          }
          if (mounted && sessionId == _prefetchSessionIdGlitch) {
            await _previousChapterGlitch.preparePage(page, provider); // GLITCH
            if (!mounted || sessionId != _prefetchSessionIdGlitch) return;
            if (i >= pages.length || !identical(pages[i], page)) continue;
            _upscalePrefetchGlitch.maybeAdd(
              index: i,
              pageKey: page.widgetKey(i), // GLITCH
              startIdx: startIdx,
              path: page.resolvedFilePath,
              mode: upscaleMode,
            );
            _translatePrefetchGlitch.maybeAdd(
              index: i,
              startIdx: startIdx,
              path: page.resolvedFilePath,
              page: page,
            );
          }
        } catch (_) {
          if (mounted && sessionId == _prefetchSessionIdGlitch) {
            _upscalePrefetchGlitch.failed(
              i,
              pageKey: page.widgetKey(i),
            ); // GLITCH
            _translatePrefetchGlitch.skip(i, startIdx: startIdx);
          }
        }
      }
    }

    await Future.wait([worker(), worker(), worker()]);
  }
}
