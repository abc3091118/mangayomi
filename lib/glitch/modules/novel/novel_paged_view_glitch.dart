part of '../../../modules/novel/novel_reader_view.dart';

extension _NovelPagedViewGlitch on _NovelWebViewState {
  Widget _buildPaginatedSpreadGlitch({
    required StateSetter update,
    required PageMode effectivePageMode,
    required String htmlData,
    required int fontSize,
    required double lineHeight,
    required int padding,
    required String? fontFamily,
    required bool removeExtraSpacing,
    required int paragraphSpacing,
    required TextAlign textAlignEnum,
    required Color parsedTextColor,
    required Color parsedBackgroundColor,
    required ({int paragraph, int wordStart, int wordEnd}) tts,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDouble = effectivePageMode == PageMode.doublePage;
        final singlePageWidth = isDouble
            ? (constraints.maxWidth - 1.0) / 2
            : constraints.maxWidth;
        final pageHeight = constraints.maxHeight;
        final prepared = ref.watch(novelPreparedChapterProviderGlitch);
        final revision = (
          singlePageWidth,
          pageHeight,
          fontSize,
          lineHeight,
          padding,
          fontFamily,
          removeExtraSpacing,
          paragraphSpacing,
          textAlignEnum,
          MediaQuery.textScalerOf(context),
          MediaQuery.devicePixelRatioOf(context),
          Directionality.of(context),
          parsedTextColor,
          parsedBackgroundColor,
        );
        Widget measure(String page, EpubNovel? book) => _buildNovelHtmlWidget(
          context: context,
          htmlData: page,
          fontFamily: fontFamily,
          fontSize: fontSize,
          lineHeight: lineHeight,
          padding: padding,
          textAlign: textAlignEnum,
          removeExtraSpacing: removeExtraSpacing,
          textColor: parsedTextColor,
          backgroundColor: parsedBackgroundColor,
          showTts: false,
          tts: (paragraph: -1, wordStart: 0, wordEnd: 0),
          measureOnlyGlitch: true,
          measureBookGlitch: book,
        );

        if (_cachedPaginationTextScaler !=
                MediaQuery.textScalerOf(context) || // GLITCH
            _cachedPaginationParagraphSpacingGlitch != paragraphSpacing ||
            cachedPagination == null ||
            _cachedPaginationWidth != singlePageWidth ||
            _cachedPaginationHeight != pageHeight ||
            _cachedPaginationFontSize != fontSize ||
            _cachedPaginationLineHeight != lineHeight ||
            _cachedPaginationPadding != padding ||
            _cachedPaginationHtml != htmlData ||
            _cachedPaginationFontFamily != fontFamily ||
            _cachedPaginationRemoveExtraSpacing != removeExtraSpacing ||
            _cachedPaginationTextAlign != textAlignEnum) {
          _beginNovelReflowGlitch();
          cachedPagination = _novelPaginationGlitch.request(
            // GLITCH
            context: context,
            prepared: prepared.pagesFor((chapter.id, htmlData, revision)),
            html: htmlData,
            width: singlePageWidth,
            height: pageHeight,
            onComplete: (result) {
              if (mounted) update(() => cachedPagination = result);
            },
            pageBuilder: (page) => measure(page, epubBook),
          );
          _cachedPaginationTextScaler = MediaQuery.textScalerOf(
            context,
          ); // GLITCH
          _cachedPaginationParagraphSpacingGlitch = paragraphSpacing;
          _cachedPaginationWidth = singlePageWidth;
          _cachedPaginationHeight = pageHeight;
          _cachedPaginationFontSize = fontSize;
          _cachedPaginationLineHeight = lineHeight;
          _cachedPaginationPadding = padding;
          _cachedPaginationHtml = htmlData;
          _cachedPaginationFontFamily = fontFamily;
          _cachedPaginationRemoveExtraSpacing = removeExtraSpacing;
          _cachedPaginationTextAlign = textAlignEnum;
        }

        // GLITCH
        final status = _novelPaginationGlitch.status(context, () {
          update(() => cachedPagination = null);
        });
        if (status != null) {
          if (!_novelPaginationGlitch.pending) {
            novelChapterReadyGlitch(context, chapter.id!);
          }
          return status;
        }

        if (!scrollRestoreScheduled) {
          scrollRestoreScheduled = true;
          final progress =
              _novelReflowProgressGlitch ??
              double.tryParse(
                _novelInitialProgressGlitch ?? '', // GLITCH
              ) ??
              0.0;
          final targetIndex = isDouble
              ? cachedPagination!.spreadForProgress(progress)
              : cachedPagination!.pageForProgress(progress);
          currentSpreadIndex = targetIndex;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (spreadController.hasClients) {
              spreadController.jumpToPage(targetIndex);
              scrolled = true;
              _novelReflowProgressGlitch = null;
              novelChapterReadyGlitch(context, chapter.id!);
            }
          });
        }

        final pagination = cachedPagination!;
        final totalCount = isDouble
            ? pagination.spreadCount
            : pagination.pageCount;

        final itemCount = _novelBoundaryGlitch.pageCount(
          totalCount,
          hasPrevious: _novelPreviousGlitch != null,
          hasNext: _novelNextGlitch != null,
        );
        if (spreadController case final NovelPageControllerGlitch pages) {
          pages.lead = _novelBoundaryGlitch.lead ? 1 : 0;
        }
        final view = Container(
          color: parsedBackgroundColor,
          child: PageView.builder(
            controller: spreadController,
            physics: novelPagePhysicsGlitch(readerController.getReaderMode()),
            itemCount: itemCount, // GLITCH
            onPageChanged: (rawIndexGlitch) {
              // GLITCH
              final pageIndex = _novelBoundaryGlitch.pageChanged(
                rawIndexGlitch,
                totalCount,
              ); // GLITCH
              if (pageIndex == null) return; // GLITCH
              currentSpreadIndex = pageIndex;
              final progress = isDouble
                  ? pagination.progressForSpread(pageIndex)
                  : pagination.progressForPage(pageIndex);
              offset = progress * (maxOffset > 0 ? maxOffset : 100);
              maxOffset = (maxOffset > 0 ? maxOffset : 100);
              if (scrolled) {
                readerController.setChapterOffset(offset, maxOffset, false);
              }
              rebuildDetail.add(offset);
            },
            itemBuilder: (context, rawIndexGlitch) {
              // GLITCH
              final index = _novelBoundaryGlitch.contentIndex(
                rawIndexGlitch,
                totalCount,
              ); // GLITCH
              if (index == null) {
                return _novelBoundaryPageGlitch(rawIndexGlitch == 0); // GLITCH
              }
              Widget page(String html) => ClipRect(
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: _buildNovelHtmlWidget(
                    context: context,
                    htmlData: html,
                    fontFamily: fontFamily,
                    fontSize: fontSize,
                    lineHeight: lineHeight,
                    padding: padding,
                    textAlign: textAlignEnum,
                    removeExtraSpacing: removeExtraSpacing,
                    textColor: parsedTextColor,
                    backgroundColor: parsedBackgroundColor,
                    showTts: showTts,
                    tts: tts,
                  ),
                ),
              );

              if (isDouble) {
                final leftHtml = pagination.leftPageForSpread(index);
                final rightHtml = pagination.rightPageForSpread(index);

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: page(leftHtml)),
                    VerticalDivider(
                      width: 1,
                      thickness: 0.5,
                      color: context.shiori.color.hairline,
                    ),
                    Expanded(
                      child: rightHtml != null
                          ? page(rightHtml)
                          : Container(color: parsedBackgroundColor),
                    ),
                  ],
                );
              } else {
                final pageHtml = pagination.pageForIndex(index);
                return page(pageHtml);
              }
            },
          ),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            view,
            for (final adjacent in [?_novelNextGlitch, ?_novelPreviousGlitch])
              _NovelAdjacentChapterGlitch(
                key: ValueKey(adjacent.id),
                chapter: adjacent,
                revision: revision,
                width: singlePageWidth,
                height: pageHeight,
                pageBuilder: measure,
              ),
          ],
        );
      },
    );
  }

  Widget _buildNovelHtmlWidget({
    required BuildContext context,
    required String htmlData,
    required String? fontFamily,
    required int fontSize,
    required double lineHeight,
    required int padding,
    required TextAlign textAlign,
    required bool removeExtraSpacing,
    required Color textColor,
    required Color backgroundColor,
    required bool showTts,
    required ({int paragraph, int wordStart, int wordEnd}) tts,
    EpubNovel? measureBookGlitch,
    bool measureOnlyGlitch = false, // GLITCH
    bool scrollFragmentGlitch = false, // GLITCH
  }) {
    showTts = showTts && htmlData.contains('data-tts-index="${tts.paragraph}"');
    final imageHeaders = novelImageHeadersGlitch(ref, chapter);
    final imagePage =
        (measureOnlyGlitch || !_readerMode.isContinuous) &&
            _cachedPaginationHeight != null
        ? _cachedPaginationHeight! - 2 * padding - novelImagePageInsetGlitch
        : null;
    return NovelRetainedHtmlGlitch(
      // GLITCH
      revision: (
        htmlData,
        fontFamily,
        fontSize,
        lineHeight,
        padding,
        textAlign,
        removeExtraSpacing,
        NovelDefaultsGlitch.current.paragraphSpacing,
        textColor,
        backgroundColor,
        showTts,
        showTts ? tts : null,
        measureOnlyGlitch,
        scrollFragmentGlitch,
        _readerMode,
        _cachedPaginationHeight,
        measureOnlyGlitch ? measureBookGlitch : epubBook,
        imageHeaders,
      ),
      builder: (context) => novelPageTextScaleGlitch(
        // GLITCH
        context: context,
        fontSize: fontSize.toDouble(),
        paged: measureOnlyGlitch || !_readerMode.isContinuous, // GLITCH
        pageHeight: measureOnlyGlitch
            ? null
            : _cachedPaginationHeight, // GLITCH
        builder: (effectiveFontSize) => Html(
          data:
              !measureOnlyGlitch &&
                  (!_readerMode.isContinuous || scrollFragmentGlitch) &&
                  showTts
              ? NovelTtsService.instance.highlightPageGlitch(
                  htmlData,
                  tts.paragraph,
                  tts.wordStart,
                  tts.wordEnd,
                )
              : htmlData, // GLITCH
          style: {
            "body": Style(
              fontFamily: fontFamily,
              fontSize: FontSize(effectiveFontSize), // GLITCH
              color: textColor,
              backgroundColor: backgroundColor,
              margin: Margins.zero,
              padding: scrollFragmentGlitch
                  ? HtmlPaddings.symmetric(horizontal: padding.toDouble())
                  : HtmlPaddings.all(padding.toDouble()), // GLITCH
              lineHeight: LineHeight(lineHeight),
              textAlign: textAlign,
            ),
            "p": Style(
              fontFamily: fontFamily,
              margin: Margins.only(
                bottom: novelParagraphSpacingGlitch(removeExtraSpacing),
              ),
              fontSize: FontSize(effectiveFontSize), // GLITCH
              lineHeight: LineHeight(lineHeight),
              textAlign: textAlign,
            ),
            "div": Style(
              fontFamily: fontFamily,
              fontSize: FontSize(effectiveFontSize), // GLITCH
              lineHeight: LineHeight(lineHeight),
              textAlign: textAlign,
            ),
            "span": Style(
              fontFamily: fontFamily,
              fontSize: _readerMode.isContinuous && !measureOnlyGlitch
                  ? FontSize(effectiveFontSize)
                  : null, // GLITCH
              lineHeight: LineHeight(lineHeight),
            ),
            "h1, h2, h3, h4, h5, h6": Style(
              fontFamily: fontFamily,
              color: textColor,
              lineHeight: LineHeight(lineHeight),
              textAlign: textAlign,
            ),
            // shiori: document styling on the user-selected book background
            "a": Style(
              color: Colors.blue, // shiori: document colours on the reader-selected book background
              textDecoration: TextDecoration.underline,
            ),
            // shiori: document styling on the user-selected book background
            "img": Style(
              width: Width(100, Unit.percent),
              height: Height.auto(),
            ),
            // shiori: document styling on the user-selected book background
            "table": Style(
              border: Border.all(color: Colors.grey, width: 1), // shiori: document colours on the reader-selected book background
              margin: Margins.symmetric(vertical: 10),
            ),
            // shiori: document styling on the user-selected book background
            "td, th": Style(
              border: Border.all(color: Colors.grey, width: 0.5), // shiori: document colours on the reader-selected book background
              padding: HtmlPaddings.all(8),
            ),
            // shiori: document styling on the user-selected book background
            "th": Style(
              fontWeight: FontWeight.bold,
              backgroundColor: Colors.grey.withValues(alpha: 0.2), // shiori: document colours on the reader-selected book background
            ),
            // shiori: document styling on the user-selected book background
            "blockquote": Style(
              border: Border(left: BorderSide(color: Colors.grey, width: 4)), // shiori: document colours on the reader-selected book background
              padding: HtmlPaddings.only(left: 15),
              margin: Margins.symmetric(vertical: 10),
              fontStyle: FontStyle.italic,
            ),
            // shiori: document styling on the user-selected book background
            "pre, code": Style(
              backgroundColor: Colors.grey.withValues(alpha: 0.2), // shiori: document colours on the reader-selected book background
              padding: HtmlPaddings.all(8),
              fontFamily: 'monospace',
            ),
            "hr": Style(margin: Margins.symmetric(vertical: 20)),
            if (showTts && tts.paragraph >= 0)
              "[data-tts-active]": Style(
                // shiori: TTS paragraph wash, same value as the upstream continuous view
                backgroundColor: context.shiori.color.accentInk.withValues(
                  alpha: 0.10,
                ),
                border: (!_readerMode.isContinuous || scrollFragmentGlitch)
                    ? null
                    : Border(
                        // GLITCH
                        left: BorderSide(
                          color: context.shiori.color.accentInk,
                          width: 3,
                        ),
                      ),
                padding: (!_readerMode.isContinuous || scrollFragmentGlitch)
                    ? null
                    : HtmlPaddings.only(left: 8), // GLITCH
              ),
            if (showTts && tts.paragraph >= 0)
              "[data-tts-word]": Style(
                // shiori: TTS word wash, same value as the upstream continuous view
                backgroundColor: context.shiori.color.accentInk.withValues(
                  alpha: 0.35,
                ),
                textDecoration: TextDecoration.underline,
                textDecorationColor: context.shiori.color.accentInk,
              ),
          },
          extensions: [
            TagExtension(
              tagsToExtend: {"img", "source"},
              builder: (extensionContext) {
                final element = extensionContext.node as dom.Element;
                final customWidget = _buildCustomWidgets(
                  element,
                  measureOnlyGlitch ? measureBookGlitch : epubBook,
                );
                if (customWidget != null) {
                  return customWidget;
                }
                return novelRemoteImageGlitch(
                      element,
                      headers: imageHeaders,
                      pageHeight: imagePage,
                      measureOnly: measureOnlyGlitch,
                    ) ??
                    const SizedBox.shrink();
              },
            ),
          ],
          onLinkTap: (url, attributes, element) {
            if (url != null) {
              context.push("/mangawebview", extra: {'url': url, 'title': url});
            }
          },
        ),
      ),
    ); // GLITCH
  }

  Widget? _buildCustomWidgets(dom.Element element, EpubNovel? book) {
    if (book == null) return null;

    if (element.localName == "img" && element.getSrc != null) {
      final src = element.getSrc!;
      final fileName = src.split("/").last;
      final image = book.images
          .firstWhereOrNull(
            (img) =>
                img.name.endsWith(fileName) ||
                img.name.contains(fileName.replaceAll('%20', ' ')),
          )
          ?.content;

      if (image != null) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: widgets.Image(
            errorBuilder: (context, error, stackTrace) => Container(
              padding: const EdgeInsets.all(8),
              color: context.shiori.color.error.background,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Symbols.broken_image_rounded,
                    color: context.shiori.color.error.foreground,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Image not loaded: $fileName',
                      style: context.shiori.text.meta.copyWith(
                        color: context.shiori.color.error.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            fit: BoxFit.contain,
            image: ResizeImage(
              MemoryImage(image),
              width: View.of(context).physicalSize.width.round(),
            ),
          ),
        );
      }
    }

    return null;
  }
}
