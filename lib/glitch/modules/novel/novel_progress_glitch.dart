part of '../../../modules/novel/novel_reader_view.dart';

extension _NovelProgressViewGlitch on _NovelWebViewState {
  Widget _novelProgressBannerGlitch(PageMode mode) => NovelScrollProgressBanner(
    rebuildStream: rebuildDetail.stream,
    isContinuous: _readerMode.isContinuous,
    cachedPagination: () => cachedPagination,
    effectivePageMode: mode,
    currentSpreadIndex: () => currentSpreadIndex,
    offset: () => offset,
    maxOffset: () => maxOffset,
  );

  Widget _withNovelProgressGlitch(Widget child) => PopScope<void>(
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) return;
      _readingStopwatch.stop();
      _saveNovelProgressGlitch();
    },
    child: child,
  );

  void _beginNovelReflowGlitch() {
    if (scrolled) {
      updatePaginatedOffsetBeforeDispose(_readerMode);
      if (maxOffset > 0) {
        _novelReflowProgressGlitch ??= (offset / maxOffset).clamp(0.0, 1.0);
      }
    }
    scrolled = false;
    scrollRestoreScheduled = false;
  }

  void _saveNovelProgressGlitch() {
    if (scrolled) {
      updatePaginatedOffsetBeforeDispose(_readerMode);
      readerController.setChapterOffset(offset, maxOffset, true);
    } else if (_novelReflowProgressGlitch case final progress?) {
      readerController.setChapterOffset(progress, 1, true);
    }
    final seconds = _readingStopwatch.elapsed.inSeconds;
    _readingStopwatch.reset();
    unawaited(readerController.setHistoryUpdate(elapsedSeconds: seconds));
  }
}
