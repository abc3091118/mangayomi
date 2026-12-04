import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/glitch/providers/download_ahead_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/glitch/utils/toast_glitch.dart';
import 'package:material_ui/material_ui.dart';

class DownloadAheadTileGlitch extends ConsumerWidget {
  const DownloadAheadTileGlitch.novel({super.key}) : anime = false;
  const DownloadAheadTileGlitch.anime({super.key}) : anime = true;
  final bool anime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ko = context.koGlitch;
    final provider = anime
        ? animeDownloadAheadProviderGlitch
        : novelDownloadAheadProviderGlitch;
    final setting = ref.watch(provider);
    final title = anime
        ? (ko ? '애니 보는 중 미리 다운로드' : 'Download ahead while watching anime')
        : (ko ? '소설 읽는 중 미리 다운로드' : 'Download ahead while reading novels');
    return ShioriSettingRow(
      title: title,
      trailing: Text('${setting.asData?.value ?? 0}'),
      onTap: !setting.hasValue
          ? null
          : () async {
              var text = '${setting.asData?.value ?? 0}';
              final entered = await showDialog<int>(
                context: context,
                builder: (context) => ShioriDialog(
                  title: title,
                  content: TextFormField(
                    initialValue: text,
                    onChanged: (value) => text = value,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      helperText: ko
                          ? '0 ~ ${DownloadAheadGlitch.max}, 0은 끄기'
                          : '0 to ${DownloadAheadGlitch.max}, 0 is off',
                    ),
                  ),
                  actions: [
                    ShioriButton.quiet(
                      onPressed: () => Navigator.pop(context),
                      label: ko ? '취소' : 'Cancel',
                    ),
                    ShioriButton(
                      onPressed: () => Navigator.pop(
                        context,
                        int.tryParse(text.trim()) ?? -1,
                      ),
                      label: ko ? '저장' : 'Save',
                    ),
                  ],
                ),
              );
              if (entered == null || !context.mounted) return;
              try {
                await ref.read(provider.notifier).set(entered);
              } catch (_) {
                if (context.mounted) toastSaveFailedGlitch(context);
              }
            },
    );
  }
}
