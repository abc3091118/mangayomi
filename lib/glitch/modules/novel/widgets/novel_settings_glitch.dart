import 'package:mangayomi/glitch/modules/reader_common/page_translate_settings_glitch.dart';

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/glitch/modules/main_view/menu_always_glitch.dart';
import 'package:mangayomi/glitch/providers/chrome_options_glitch.dart';
import 'package:mangayomi/glitch/utils/duo_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/general/widgets/reader_keys_tile_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/general/widgets/novel_defaults_tile_glitch.dart';

class NovelReaderSettingsGlitch extends StatelessWidget {
  const NovelReaderSettingsGlitch({super.key, this.mangaId});
  final int? mangaId;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Padding(
      padding: const EdgeInsets.all(ShioriSpace.s12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const NovelDefaultsTilesGlitch(),
          PageTranslateTilesGlitch(mangaId: mangaId, novel: true),
          if (DuoGlitch.current)
            const ChromeOptionTileGlitch(ChromeOptionGlitch.duoReaderRail),
          if (Platform.isAndroid) const ReaderKeysTilesGlitch(),
        ],
      ),
    ),
  );
}
