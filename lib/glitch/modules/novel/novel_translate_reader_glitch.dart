part of '../../../modules/novel/novel_reader_view.dart';

extension _NovelTranslationReaderGlitch on _NovelWebViewState {
  void _novelTranslationChangedGlitch(NovelWebView oldWidget) {
    final previous = oldWidget.result.asData?.value.$1;
    final current = widget.result.asData?.value.$1;
    if (previous == null || current == null || previous == current) return;
    NovelTtsService.instance.stop();
    chapterMinutes = null;
    if (!_readerMode.isContinuous) {
      _beginNovelReflowGlitch();
      return;
    }
    if (!scrolled) return;
    updatePaginatedOffsetBeforeDispose(_readerMode);
    final progress = maxOffset > 0 ? (offset / maxOffset).clamp(0.0, 1.0) : 0.0;
    if (!useNovelLazyScrollGlitch(current)) {
      scrolled = scrollRestoreScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !scrollController.hasClients) return;
        scrollController.jumpTo(
          scrollController.position.maxScrollExtent * progress,
        );
      });
    }
  }
}
