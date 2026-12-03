part of '../../../../modules/manga/reader/reader_view.dart';

class _PreviousChapterGlitch {
  _PreviousChapterGlitch(this.reader, this._setState);

  final _MangaChapterPageGalleryState reader;
  final StateSetter _setState;
  final _gesture = PreviousChapterGestureGlitch();
  bool _loading = false;
  bool adjusting = false;
  int generation = 0;
  bool readingBackward = false;

  List<int> prefetchIndices(int start, int end, int beginning) {
    final forward = [for (var i = start + 1; i <= end; i++) i];
    final backward = [for (var i = start - 1; i >= beginning; i--) i];
    return [
      start,
      if (readingBackward) ...backward,
      ...forward,
      if (!readingBackward) ...backward,
    ];
  }

  Future<Size?> preparePage(
    UChapDataPreload page,
    ImageProvider provider,
  ) async {
    if (!reader.mounted || !reader._cachedReaderMode.isContinuous) return null;
    return prepareReaderPageSizeGlitch(
      page,
      provider,
      cropBorders: reader.ref.read(cropBordersStateProvider),
    );
  }

  Future<void> _preparePrevious(GetChapterPagesModel data) async {
    if (!reader._cachedReaderMode.isContinuous) return;
    final viewport = MediaQuery.sizeOf(reader.context);
    final horizontal = reader._cachedReaderMode.isHorizontalContinuous;
    final sidePadding = reader.ref.read(webtoonSidePaddingStateProvider) / 100;
    final width = viewport.width * (1 - sidePadding * 2);
    final target =
        (horizontal ? viewport.width : viewport.height) *
        (1 + reader.pagePreloadAmount.clamp(1, 3) * 1.5);
    var prepared = 0.0;
    for (final page in data.uChapDataPreload.reversed) {
      if (!_atStart) return;
      try {
        final size = await preparePage(
          page,
          page.getImageProvider(reader.ref, true),
        );
        if (size == null || !reader.mounted) break;
        final rotate =
            reader.ref.read(dualPageRotateToFitStateProvider) &&
            size.width > size.height;
        final aspect = rotate
            ? size.height / size.width
            : size.width / size.height;
        prepared += horizontal ? viewport.height * aspect : width / aspect;
      } catch (_) {
        break;
      }
      if (prepared >= target) break;
    }
  }

  bool get _atStart {
    if (!reader.mounted || reader.isCurrentPageZoomed) return false;
    if (reader._cachedReaderMode.isContinuous) {
      final controller = reader._continuousScrollController;
      return controller.hasClients &&
          controller.position.pixels <= controller.position.minScrollExtent;
    }
    final controller = reader._extendedController;
    return reader._currentIndex == 0 &&
        controller.hasClients &&
        controller.position.pixels <= controller.position.minScrollExtent;
  }

  void onScroll(ScrollNotification notification) {
    if (notification.depth == 0 &&
        notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.scrollDelta != 0) {
      readingBackward = (notification.scrollDelta ?? 0) < 0;
    }
    if (_gesture.handle(notification) && _atStart) unawaited(_open());
  }

  bool navigate(bool forward) {
    if (adjusting) return true;
    readingBackward = !forward;
    if (forward || !_atStart || !reader._readerController.hasPreviousChapter) {
      return false;
    }
    unawaited(_open());
    return true;
  }

  Future<void> _open() async {
    if (_loading || adjusting || !reader._readerController.hasPreviousChapter) {
      return;
    }
    _loading = true;
    final ko = Localizations.localeOf(reader.context).languageCode == 'ko';
    final dismiss = botToast(
      ko ? '이전 회차 준비 중' : 'Preparing previous chapter',
      second: 60,
      leading: toastSpinnerGlitch(reader.context),
      dismissDirections: const [DismissDirection.none],
    );
    readingBackward = true;
    final current = reader.chapter;
    final mode = reader._cachedReaderMode;
    try {
      final previous = reader._readerController.getPrevChapter();
      final data = await reader.ref.read(
        getChapterPagesProvider(chapter: previous).future,
      );
      if (!reader.mounted) return;
      await _preparePrevious(data);
      if (!_atStart ||
          reader.chapter != current ||
          reader._cachedReaderMode != mode) {
        return;
      }
      if (data.uChapDataPreload.isEmpty) {
        throw StateError('No pages in previous chapter');
      }

      adjusting = true;
      reader._saveCurrentPage(reader.getCurrentPagesActualIndex());
      final count = await reader.preloadPreviousChapter(data, current);
      if (!reader.mounted || count == 0) return;

      ++reader._prefetchSessionIdGlitch;
      reader._upscalePrefetchGlitch.reset();
      reader._translatePrefetchGlitch.reset();
      reader.evictionAndPrefetchDebounce?.cancel();
      final oldControllers = reader.pageControllers.values.toList();
      reader.pageControllers.clear();
      reader.cropBorderCheckList.clear();
      reader._failedPageIndexes.value = {};
      final last = reader.pages[count - 1].isTransitionPage
          ? count - 2
          : count - 1;
      final target = reader.actualToPageViewIndex(count - 1);
      final start = reader.actualToPageViewIndex(count);
      reader._currentIndex = start;
      reader._currentPageViewIndex.value = start;
      reader._initialContinuousJumpPending = false;
      reader._initialContinuousTargetIndex = null;
      reader._updateChapterIfNeeded(last);
      reader._currentPageDisplayIndex.value = reader.pages[last].index ?? 0;
      _setState(() => generation++);
      await WidgetsBinding.instance.endOfFrame;
      for (final controller in oldControllers) {
        controller.dispose();
      }
      if (!reader.mounted) return;

      final arrived = await revealPreviousBoundaryGlitch(
        controller: mode.isContinuous
            ? reader._continuousScrollController
            : reader._extendedController,
        list: mode.isContinuous ? reader._listController : null,
        current: start,
        boundary: target,
        reduceMotion: MediaQuery.disableAnimationsOf(reader.context),
      );
      if (!reader.mounted || reader._cachedReaderMode != mode) return;
      if (arrived) {
        reader._currentIndex = target;
        reader._currentPageViewIndex.value = target;
        reader._initialContinuousJumpPending = mode.isContinuous;
        reader._initialContinuousTargetIndex = mode.isContinuous
            ? target
            : null;
      }
      reader._updateHasCurrentError();
      reader.scheduleEvictionsAndPrefetch();
    } catch (error, stack) {
      debugPrint('Previous chapter: $error\n$stack');
      botToast(
        ko
            ? '이전 회차를 불러오지 못했습니다. 다시 넘겨 재시도합니다.'
            : 'Could not load the previous chapter. Turn back to retry.',
        second: 5,
      );
    } finally {
      adjusting = false;
      if (reader.mounted && reader._cachedReaderMode.isContinuous) {
        reader._readProgressListener();
      } else if (reader.mounted && reader._extendedController.hasClients) {
        final page = reader._extendedController.page;
        if (page != null) unawaited(reader._onPageChanged(page.round()));
      }
      _loading = false;
      dismiss();
    }
  }
}
