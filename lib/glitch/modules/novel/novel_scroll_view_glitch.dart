part of '../../../modules/novel/novel_reader_view.dart';

class _NovelTtsIndexGlitch {
  String? _source;
  (String, int)? _indexed;
  (String, int) read(String html) {
    if (_source != html) {
      _source = html;
      _indexed = NovelTtsService.instance.highlightHtml(html, -1);
    }
    return _indexed!;
  }
}

extension _NovelScrollViewGlitch on _NovelWebViewState {
  void _novelReaderTapGlitch([double? offset]) => _novelScrollTapGlitch.run(
    () => offset == null ? _isViewFunction() : _onBtnTapped(offset),
    continuous: _readerMode.isContinuous,
  );

  Widget? _longNovelScrollGlitch(
    BuildContext context,
    String html,
    ({
      String? fontFamily,
      int fontSize,
      double lineHeight,
      int padding,
      TextAlign textAlign,
      bool removeExtraSpacing,
      int paragraphSpacing,
      Color textColor,
      Color backgroundColor,
    })
    style,
    ({int paragraph, int wordStart, int wordEnd}) tts,
  ) {
    if (!useNovelLazyScrollGlitch(html)) return null;
    final indexed = _novelTtsIndexGlitch.read(html);
    ttsTotalBlocks = showTts ? indexed.$2 : 0;
    Widget fragment(String html, bool highlight) => _buildNovelHtmlWidget(
      context: context,
      htmlData: html,
      fontFamily: style.fontFamily,
      fontSize: style.fontSize,
      lineHeight: style.lineHeight,
      padding: style.padding,
      textAlign: style.textAlign,
      removeExtraSpacing: style.removeExtraSpacing,
      textColor: style.textColor,
      backgroundColor: style.backgroundColor,
      showTts: highlight,
      tts: tts,
      scrollFragmentGlitch: true,
    );
    return ColoredBox(
      color: style.backgroundColor,
      child: NovelContinuousViewGlitch(
        key: ValueKey(chapter.id),
        html: indexed.$1,
        revision: (style, epubBook),
        controller: scrollController,
        initialProgress: maxOffset > 0
            ? offset / maxOffset
            : double.tryParse(_novelInitialProgressGlitch ?? '') ?? 0,
        padding: style.padding.toDouble(),
        onTap: _novelReaderTapGlitch,
        onFallbackReady: () => novelChapterReadyGlitch(context, chapter.id!),
        onReady: () {
          if (!mounted) return;
          scrolled = scrollRestoreScheduled = true;
          onScroll();
          novelChapterReadyGlitch(context, chapter.id!);
          if (_autoScroll.value && _isContinuousMode()) startAutoScroll();
        },
        builder: (html) => fragment(html, false),
        paintBuilder: (html) => fragment(
          html,
          showTts && html.contains('data-tts-index="${tts.paragraph}"'),
        ),
      ),
    );
  }
}

extension _NovelBoundaryGlitch on _NovelWebViewState {
  Chapter? get _novelPreviousGlitch =>
      _novelNeighboursGlitch.read(readerController).$1;
  Chapter? get _novelNextGlitch =>
      _novelNeighboursGlitch.read(readerController).$2;

  Future<void> _novelGoToChapterGlitch(bool next) async {
    if (!novelChapterInteractiveGlitch(context, chapter.id!)) return;
    if (next
        ? !readerController.hasNextChapter
        : !readerController.hasPreviousChapter) {
      return;
    }
    final target = next
        ? readerController.getNextChapter()
        : readerController.getPrevChapter();
    if (next &&
        !await confirmSkippingMissingChapters(
          context,
          readerController,
          target,
        )) {
      return;
    }
    if (!mounted) return;
    if (novelChapterHostGlitch(context, target, next)) return;
    NovelChapterBoundaryGlitch.openAtBoundary(target, next: next);
    pushReplacementMangaReaderView(context: context, chapter: target);
  }

  Widget _novelBoundaryPageGlitch(bool leading) =>
      NovelChapterBoundaryPageGlitch(
        leading: leading,
        chapter: chapter,
        previous: _novelPreviousGlitch,
        next: _novelNextGlitch,
        mangaName: readerController.getMangaName(),
        readerMode: _readerMode,
        onProceed: _goToChapter,
      );

  Widget _novelBoundaryViewGlitch() {
    _novelBoundaryGlitch.paged = !_readerMode.isContinuous;
    return NovelChapterBoundaryViewGlitch(
      boundary: _novelBoundaryGlitch,
      chapter: chapter,
      previous: _novelPreviousGlitch,
      next: _novelNextGlitch,
      mangaName: readerController.getMangaName(),
      readerMode: _readerMode,
      onProceed: _goToChapter,
    );
  }
}
