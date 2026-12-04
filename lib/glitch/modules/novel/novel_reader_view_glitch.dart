// ignore_for_file: invalid_use_of_protected_member
part of '../../../modules/novel/novel_reader_view.dart';

extension _NovelReaderViewGlitch on _NovelWebViewState {
  void _disposeGlitch() {
    DuoReaderTurnGlitch.detach(this);
    _novelPaginationGlitch.dispose(); // GLITCH
    _novelBoundaryGlitch.dispose(); // GLITCH
    _readingStopwatch.stop();
    WidgetsBinding.instance.removeObserver(this);
    final lastReaderGlitch =
        --_NovelWebViewState._mountedReadersGlitch == 0; // GLITCH
    if (lastReaderGlitch) {
      // GLITCH
      VolumeKeys.disable();
      releaseReaderOrientation();
      applyReaderScreenBrightness(-1);
    }
    _saveNovelProgressGlitch(); // GLITCH
    scrollController.removeListener(onScroll);
    scrollController.dispose();
    rebuildDetail.close();
    disposeAutoScroll();
    _autoScroll.removeListener(onAutoScrollChanged);
    _autoScroll.value = false;
    _autoScroll.dispose();
    _autoScrollPage.dispose();
    _keyboardFocusNode.dispose();
    disposePaginationAndTts();
    if (lastReaderGlitch) {
      // GLITCH
      if (isDesktop) {
        setFullScreen(value: false);
      } else {
        restoreSystemUI();
      }
      WakelockPlus.disable();
    }
    final discordReaderSession = _discordReaderSession;
    if (discordReaderSession != null) {
      unawaited(discordRpc?.endReaderSession(discordReaderSession));
    }
  }

  void _didChangeAppLifecycleStateGlitch(AppLifecycleState state) {
    final keepOn = ref.read(keepScreenOnReaderStateProvider);
    if (state == AppLifecycleState.inactive || // GLITCH
        state == AppLifecycleState.hidden || // GLITCH
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _readingStopwatch.stop();
      if (!_novelSuspendedGlitch) _saveNovelProgressGlitch(); // GLITCH
      _novelSuspendedGlitch = true; // GLITCH
      if (keepOn) {
        WakelockPlus.disable();
      }
      VolumeKeys.disable();
      applyReaderScreenBrightness(-1);
    } else if (state == AppLifecycleState.resumed) {
      _novelSuspendedGlitch = false; // GLITCH
      _readingStopwatch.start();
      if (keepOn) {
        WakelockPlus.enable();
      }
      _setVolumeKeys(ref.read(volumeKeysPagingStateProvider));
      applyReaderScreenBrightness(
        ref.read(readerScreenBrightnessStateProvider),
      );
    }
  }

  void _initStateGlitch() {
    DuoReaderTurnGlitch.attach(
      this,
      (forward) => _onBtnTapped(forward ? 100 : -100),
      _isViewFunction,
    );
    _NovelWebViewState._mountedReadersGlitch++; // GLITCH
    ref.listenManual(
      novelReaderControllerProvider(chapter: chapter),
      (_, _) {},
    ); // GLITCH
    readerController = ref.read(
      novelReaderControllerProvider(chapter: chapter).notifier,
    );
    chapter = readerController.chapter; // GLITCH
    _novelInitialProgressGlitch = NovelChapterBoundaryGlitch.initialProgress(
      chapter,
    ); // GLITCH
    readerController.setHistoryUpdate(); // GLITCH
    WidgetsBinding.instance.addObserver(this);
    _readingStopwatch.start();
    _autoScroll.addListener(onAutoScrollChanged);
    _initWakelock();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _setVolumeKeys(ref.read(volumeKeysPagingStateProvider));
        applyReaderOrientation(ref.read(readerOrientationStateProvider));
        applyReaderScreenBrightness(
          ref.read(readerScreenBrightnessStateProvider),
        );
      }
      scrollController.addListener(onScroll);
      final initFontSize = ref.read(novelFontSizeStateProvider);
      setState(() {
        fontSize = initFontSize;
      });
      if (_autoScroll.value && _isContinuousMode()) {
        startAutoScroll();
      }
    });
    if (!isDesktop && ref.read(fullScreenReaderStateProvider)) {
      hideSystemBarsGlitch(SystemBarsSurfaceGlitch.novel); // GLITCH
    }
    _discordReaderSession = discordRpc?.beginReaderSession();
    discordRpc?.showChapterDetails(ref, chapter);

    initTtsSubscriptions();
  }

  Widget _buildGlitch(BuildContext context) {
    _novelNeighboursGlitch.reset();
    ref.listen<bool>(volumeKeysPagingStateProvider, (_, on) {
      _setVolumeKeys(on);
    });
    ref.listen<int>(readerOrientationStateProvider, (_, value) {
      applyReaderOrientation(value);
    });
    ref.listen<int>(readerScreenBrightnessStateProvider, (_, value) {
      applyReaderScreenBrightness(value);
    });
    ref.listen(keepScreenOnReaderStateProvider, (_, next) {
      if (next) {
        WakelockPlus.enable();
      } else {
        WakelockPlus.disable();
      }
    });
    final backgroundColor = ref.watch(backgroundColorStateProvider);
    final doublePageAuto = ref.watch(doublePageAutoStateProvider);
    final orientation = MediaQuery.orientationOf(context);
    final effectivePageMode = doublePageAuto
        ? (orientation == Orientation.landscape
              ? PageMode.doublePage
              : PageMode.onePage)
        : _pageMode;

    syncPaginationModeTransition(
      effectivePageMode: effectivePageMode,
      readerMode: _readerMode,
      autoScroll: _autoScroll,
      stopAutoScroll: stopAutoScroll,
      startAutoScroll: startAutoScroll,
    );

    return _withNovelProgressGlitch(
      ReaderKeyboardHandler(
        // GLITCH
        onEscape: () => _goBack(context),
        onFullScreen: () => _setFullScreen(),
        onNextChapter: () => _goToChapter(true),
        onPreviousChapter: () => _goToChapter(false),
        onNextPage: () => _onBtnTapped(100),
        onPreviousPage: () => _onBtnTapped(-100),
        onToggleUI: _isViewFunction,
        onShowShortcuts: () => showReaderShortcuts(
          context,
          zoom: false,
          bindings: ref.read(keyBindingsStateProvider),
        ),
        bindings: ref.watch(keyBindingsStateProvider),
      ).wrapWithKeyboardListener(
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification is ScrollStartNotification) {
              if (notification.dragDetails != null) {
                isUserDragging = true;
              }
            } else if (notification is ScrollEndNotification) {
              isUserDragging = false;
            }
            if (notification is UserScrollNotification) {
              if (notification.direction == ScrollDirection.idle) {
                if (_isView) {
                  _isViewFunction();
                }
              }
            }
            _novelBoundaryGlitch.handle(
              notification,
              hasPrevious: _novelPreviousGlitch != null,
              hasNext: _novelNextGlitch != null,
            ); // GLITCH
            return true;
          },
          child: ReaderVolumeKeysGlitch(
            // GLITCH
            scroll: _readerMode.isContinuous ? scrollController : null,
            onPage: (forward) => _onBtnTapped(forward ? 100 : -100),
            child: _novelScrollTapGlitch.wrap(
              // GLITCH
              continuous: _readerMode.isContinuous,
              controller: scrollController,
              child: NovelReaderSurfaceGlitch(
                // GLITCH
                child: NovelReaderSafeAreaGlitch(
                  // GLITCH
                  top: !DuoGlitch.current, // GLITCH
                  bottom: !duoFoldedGlitch(
                    MediaQuery.sizeOf(context),
                  ), // GLITCH
                  right: readerPageRightSafeGlitch(context), // GLITCH
                  child: widget.result.when(
                    data: (data) {
                      return Stack(
                        children: [
                          NovelReaderBodyGlitch(
                            // GLITCH
                            isUiVisible: _isView,
                            progress:
                                ref.watch(
                                  novelShowScrollPercentageStateProvider,
                                )
                                ? _novelProgressBannerGlitch(effectivePageMode)
                                : null,
                            child: Builder(
                              builder: (context) {
                                epubBook = data.$2;
                                currentHtmlContent = data.$1;
                                chapterMinutes ??= readingMinutes(
                                  data.$1,
                                ); // GLITCH

                                final padding = ref.watch(
                                  novelReaderPaddingStateProvider,
                                );
                                final lineHeight = ref.watch(
                                  novelReaderLineHeightStateProvider,
                                );
                                final textAlign = ref.watch(
                                  novelTextAlignStateProvider,
                                );
                                final removeExtraSpacing = ref.watch(
                                  novelRemoveExtraParagraphSpacingStateProvider,
                                );
                                final paragraphSpacing = ref
                                    .watch(novelDefaultsGlitchProvider)
                                    .paragraphSpacing;
                                final customBackgroundColor = ref.watch(
                                  novelReaderThemeStateProvider,
                                );
                                final customTextColor = ref.watch(
                                  novelReaderTextColorStateProvider,
                                );
                                final fontFamily =
                                    resolveNovelFontFamily(
                                      ref.watch(novelFontFamilyStateProvider),
                                    ) ??
                                    CustomFontsGlitch.familyFor(
                                      ref.watch(novelFontFamilyStateProvider),
                                    ) ??
                                    ref.watch(
                                      appFontFamilyProvider.select((t) => t.$2),
                                    );

                                if (!scrollRestoreScheduled &&
                                    !useNovelLazyScrollGlitch(data.$1) &&
                                    _readerMode.isContinuous) {
                                  scrollRestoreScheduled = true;
                                  Future.delayed(
                                    const Duration(milliseconds: 100),
                                    () {
                                      if (!scrolled &&
                                          mounted &&
                                          scrollController.hasClients) {
                                        scrollController
                                            .animateTo(
                                              scrollController
                                                      .position
                                                      .maxScrollExtent *
                                                  (double.tryParse(
                                                        _novelInitialProgressGlitch!, // GLITCH
                                                      ) ??
                                                      0),
                                              duration: const Duration(
                                                seconds: 1,
                                              ),
                                              curve: Curves.fastOutSlowIn,
                                            )
                                            .then((value) {
                                              if (!mounted) return;
                                              scrolled = true;
                                              novelChapterReadyGlitch(
                                                this.context,
                                                chapter.id!,
                                              ); // GLITCH
                                              if (_autoScroll.value &&
                                                  _isContinuousMode()) {
                                                startAutoScroll();
                                              }
                                            });
                                      }
                                    },
                                  );
                                }
                                return Consumer(
                                  builder: (context, ref, _) {
                                    final fontSize = ref.watch(
                                      novelFontSizeStateProvider,
                                    );
                                    return ValueListenableBuilder<
                                      ({
                                        int paragraph,
                                        int wordStart,
                                        int wordEnd,
                                      })
                                    >(
                                      valueListenable: ttsProgress,
                                      builder: (context, tts, _) {
                                        String htmlData = data.$1;
                                        // GLITCH
                                        if (!_readerMode.isContinuous) {
                                          final indexed = _novelTtsIndexGlitch
                                              .read(data.$1);
                                          htmlData = indexed.$1;
                                          ttsTotalBlocks = indexed.$2;
                                        } else if (showTts &&
                                            tts.paragraph >= 0 &&
                                            !useNovelLazyScrollGlitch(
                                              data.$1,
                                            )) {
                                          final result = NovelTtsService
                                              .instance
                                              .highlightHtml(
                                                data.$1,
                                                tts.paragraph,
                                                wordStart: tts.wordStart,
                                                wordEnd: tts.wordEnd,
                                              );
                                          htmlData = result.$1;
                                          ttsTotalBlocks = result.$2;
                                        }

                                        final parsedTextColor = parseNovelColor(
                                          customTextColor,
                                          fallback: Colors.white,
                                        );
                                        final parsedBackgroundColor =
                                            parseNovelColor(
                                              customBackgroundColor,
                                              // shiori: the book's own styles, set against whatever page colour the reader chose
                                              fallback: const Color(0xFF292832),
                                            );
                                        final textAlignEnum = getNovelTextAlign(
                                          textAlign,
                                        );

                                        if (!_readerMode.isContinuous) {
                                          return _buildPaginatedSpreadGlitch(
                                            update: setState,
                                            // GLITCH
                                            effectivePageMode:
                                                effectivePageMode,
                                            htmlData: htmlData,
                                            fontSize: fontSize,
                                            lineHeight: lineHeight,
                                            padding: padding,
                                            fontFamily: fontFamily,
                                            removeExtraSpacing:
                                                removeExtraSpacing,
                                            paragraphSpacing: paragraphSpacing,
                                            textAlignEnum: textAlignEnum,
                                            parsedTextColor: parsedTextColor,
                                            parsedBackgroundColor:
                                                parsedBackgroundColor,
                                            tts: tts,
                                          );
                                        }

                                        // GLITCH
                                        final lazyScrollGlitch =
                                            _longNovelScrollGlitch(
                                              context,
                                              htmlData,
                                              (
                                                fontFamily: fontFamily,
                                                fontSize: fontSize,
                                                lineHeight: lineHeight,
                                                padding: padding,
                                                textAlign: textAlignEnum,
                                                removeExtraSpacing:
                                                    removeExtraSpacing,
                                                paragraphSpacing:
                                                    paragraphSpacing,
                                                textColor: parsedTextColor,
                                                backgroundColor:
                                                    parsedBackgroundColor,
                                              ),
                                              tts,
                                            );
                                        if (lazyScrollGlitch != null) {
                                          return lazyScrollGlitch;
                                        }
                                        return Scrollbar(
                                          controller: scrollController,
                                          interactive: true,
                                          child: GestureDetector(
                                            behavior:
                                                HitTestBehavior.translucent,
                                            onTap: () {
                                              _novelReaderTapGlitch(); // GLITCH
                                            },
                                            child: CustomScrollView(
                                              controller: scrollController,
                                              physics:
                                                  const BouncingScrollPhysics(),
                                              slivers: [
                                                SliverToBoxAdapter(
                                                  child: NovelImageScopeGlitch(
                                                    headers:
                                                        novelImageHeadersGlitch(
                                                          ref,
                                                          chapter,
                                                        ),
                                                    child: NovelHtmlContent(
                                                      htmlData: htmlData,
                                                      fontFamily: fontFamily,
                                                      fontSize: fontSize,
                                                      lineHeight: lineHeight,
                                                      padding: padding,
                                                      textAlign: textAlignEnum,
                                                      removeExtraSpacing:
                                                          removeExtraSpacing,
                                                      textColor:
                                                          parsedTextColor,
                                                      backgroundColor:
                                                          parsedBackgroundColor,
                                                      showTts: showTts,
                                                      tts: tts,
                                                      epubBook: epubBook,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                          NovelTapZonesGlitch(
                            // GLITCH
                            isRTL: _readerMode.isRTL, // GLITCH
                            usePageTapZones: ref.watch(
                              novelTapToScrollStateProvider,
                            ),
                            isContinuousMode: _readerMode.isContinuous,
                            onPageStep: _novelReaderTapGlitch,
                            onToggleUi: () => _novelReaderTapGlitch(),
                          ),
                          _novelBoundaryViewGlitch(), // GLITCH

                          _appBar(),
                          _bottomBar(backgroundColor, effectivePageMode),
                          ReaderAutoScrollButton(
                            isContinuousMode: _readerMode.isContinuous,
                            isUiVisible: _isView,
                            autoScrollPage: _autoScrollPage,
                            autoScroll: _autoScroll,
                            onToggle: () {
                              _autoScroll.value = !_autoScroll.value;
                            },
                          ),
                          if (ttsSupported &&
                              showTts &&
                              currentHtmlContent != null)
                            Positioned(
                              bottom: _isView
                                  ? novelBottomBarHeightAbove(context)
                                  : 0,
                              left: 0,
                              right: 0,
                              child: TtsPlayerBar(
                                htmlContent: currentHtmlContent!,
                                onClose: () {
                                  if (mounted) {
                                    setState(() => showTts = false);
                                  }
                                },
                              ),
                            ),
                        ],
                      );
                    },
                    loading: () => scaffoldWith(context, const ShioriLoading()),
                    error: (err, stack) {
                      if (widget.result.isRefreshing ||
                          widget.result.isReloading) {
                        return scaffoldWith(context, const ShioriLoading());
                      }
                      novelChapterReadyGlitch(context, chapter.id!); // GLITCH
                      return scaffoldWith(
                        context,
                        ErrorState(
                          detail: err.toString(),
                          onRetry: () => ref.invalidate(
                            novelChapterContentProviderGlitch(
                              widget.chapter.id!,
                            ), // GLITCH
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ), // GLITCH
          ), // GLITCH
        ),
        focusNode: _keyboardFocusNode,
      ),
    ); // GLITCH
  }

  void _onBtnTappedGlitch(double value) {
    if (!novelChapterInteractiveGlitch(context, chapter.id!)) return; // GLITCH
    if (_novelBoundaryGlitch.tap(
      value,
      continuous: _readerMode.isContinuous,
      scroll: scrollController,
      pages: spreadController,
      hasPrevious: _novelPreviousGlitch != null,
      hasNext: _novelNextGlitch != null,
    )) {
      return; // GLITCH
    }
    if (!_readerMode.isContinuous) {
      if (spreadController.hasClients) {
        turnNovelPageGlitch(
          // GLITCH
          spreadController,
          forward: value > 0,
          mode: _readerMode,
          duration: ShioriMotion.standard,
          curve: Curves.easeOut,
        );
      }
      return;
    }
    if (scrollController.hasClients) {
      final currentOffset = scrollController.offset;
      final maxScroll = scrollController.position.maxScrollExtent;

      final newOffset = currentOffset + value;
      scrollController.animateTo(
        min(newOffset, maxScroll),
        duration: ShioriMotion.fast,
        curve: Curves.linear,
      );
    }
  }

  void _isViewFunctionGlitch() {
    final fullScreenReader = ref.read(fullScreenReaderStateProvider);
    if (mounted) {
      setState(() {
        _isView = !_isView;
      });
    }
    // GLITCH
    updateNovelMenuSystemUiGlitch(
      fullScreenReader: fullScreenReader,
      menuVisible: _isView,
    );
  }
}
