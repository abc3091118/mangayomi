import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/glitch/services/translate/download_translate_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/remote_upscale_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/glitch/utils/toast_glitch.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/downloaded_chapter.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:material_ui/material_ui.dart';

final assistantTranslateRequestsGlitch = <int>{};

List<ShioriMenuItem> assistantTranslateMenuItemsGlitch(
  BuildContext context,
  Chapter chapter,
) => [
  if (chapter.manga.value?.itemType == ItemType.manga)
    ShioriMenuItem(
      label:
          ProviderScope.containerOf(context)
                  .read(effectivePageTranslateProviderGlitch(chapter.mangaId))
                  .asData
                  ?.value
                  .cloudTranslator ==
              true
          ? (context.koGlitch ? '번역 요청' : 'Request translation')
          : (context.koGlitch
                ? '어시스턴트 번역 요청'
                : 'Request assistant translation'),
      icon: Symbols.translate_rounded,
      onSelected: () =>
          unawaited(requestAssistantTranslationGlitch(context, chapter)),
    ),
];

Future<void> requestAssistantTranslationGlitch(
  BuildContext context,
  Chapter chapter, {
  Future<DownloadedChapter?> Function(Chapter) find = findDownloadedChapter,
}) async {
  final id = chapter.id;
  final manga = chapter.manga.value;
  if (id == null ||
      manga == null ||
      !assistantTranslateRequestsGlitch.add(id)) {
    return;
  }
  final ko = context.koGlitch;
  final spinner = toastSpinnerGlitch(context);
  final container = ProviderScope.containerOf(context);
  final name = chapter.name ?? '';
  var cloud = false;
  try {
    final PageTranslateSettingGlitch setting =
        await container.read(
          pageTranslateOverrideProviderGlitch(manga.id!).future,
        ) ??
        await container.read(pageTranslateProviderGlitch.future);
    cloud = setting.cloudTranslator;
    final assistant = cloud
        ? setting.translator
        : (await RemoteUpscaleConfigStoreGlitch.read()).url.trim();
    if (assistant.isEmpty) {
      botToast(ko ? '글리치 어시스턴트 주소가 없습니다.' : 'No Glitch Assistant address.');
      return;
    }
    if (!setting.enabled ||
        setting.translator == PageTranslateSettingGlitch.translatorPlatform) {
      botToast(
        ko ? '이 작품의 번역이 글리치 어시스턴트나 AI API가 아닙니다.' : 'This title does not translate on the Glitch Assistant or an AI API.',
      );
      return;
    }
    final downloaded = await find(chapter);
    if (downloaded == null) {
      botToast(ko ? '다운로드된 페이지가 없습니다.' : 'No downloaded pages.');
      return;
    }
    final locale = container.read(l10nLocaleStateProvider);
    botToast(
      cloud
          ? (ko ? '번역 요청 중 · $name' : 'Requesting translation · $name')
          : (ko
                ? '어시스턴트 번역 요청 중 · $name'
                : 'Requesting assistant translation · $name'),
      second: 3600,
      leading: spinner,
    );
    await translateDownloadedChapterGlitch(
      chapter: chapter,
      downloaded: downloaded,
      setting: setting,
      locale: locale,
      archivePages: zipPagesGlitch,
      translate: translatePageGlitch,
    );
    final marker = await downloadTranslationMarkerGlitch(
      id,
      source: setting.resolvedSource(manga.lang),
      target: setting.resolvedTarget(locale),
      ocr: setting.ocr,
      assistant: assistant,
    );
    await marker.create(recursive: true);
    botToast(
      cloud
          ? (ko ? '번역 완료 · $name' : 'Translation done · $name')
          : (ko ? '어시스턴트 번역 완료 · $name' : 'Assistant translation done · $name'),
    );
  } catch (error, stack) {
    toastError(
      error,
      stack: stack,
      source: 'Glitch Assistant translate',
      message: cloud
          ? (ko ? '번역 실패 · $name' : 'Translation failed · $name')
          : (ko
                ? '어시스턴트 번역 실패 · $name'
                : 'Assistant translation failed · $name'),
    );
  } finally {
    assistantTranslateRequestsGlitch.remove(id);
  }
}
