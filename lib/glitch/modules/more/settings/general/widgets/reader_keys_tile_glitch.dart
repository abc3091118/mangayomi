import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:shiori/shiori.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/services/reader_keys_glitch.dart';
import 'package:mangayomi/glitch/utils/toast_glitch.dart';

class ReaderKeysTilesGlitch extends ConsumerWidget {
  const ReaderKeysTilesGlitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ko = context.koGlitch;
    final config = ref.watch(readerKeysConfigGlitchProvider);
    final notifier = ref.read(readerKeysConfigGlitchProvider.notifier);
    Future<void> save({
      bool? volumeKeys,
      bool? invertVolumeKeys,
      int? scrollPixels,
    }) async {
      try {
        await notifier.updateValues(
          volumeKeys: volumeKeys,
          invertVolumeKeys: invertVolumeKeys,
          scrollPixels: scrollPixels,
        );
      } catch (_) {
        if (context.mounted) {
          toastSaveFailedGlitch(context);
        }
      }
    }

    final scrollTitle = ko ? '스크롤 이동 픽셀' : 'Scroll step (px)';
    return Column(
      children: [
        ShioriSwitchRow(
          key: const ValueKey('glitch-reader-keys-volume'),
          title: ko ? '볼륨키로 조작' : 'Volume key navigation',
          value: config.volumeKeys,
          onChanged: (value) => save(volumeKeys: value),
        ),
        ShioriSwitchRow(
          key: const ValueKey('glitch-reader-keys-invert'),
          title: ko ? '볼륨키 조작 반전' : 'Invert volume keys',
          value: config.invertVolumeKeys,
          onChanged: (value) => save(invertVolumeKeys: value),
        ),
        ShioriSettingRow(
          key: const ValueKey('glitch-reader-keys-scroll'),
          title: scrollTitle,
          trailing: Text(
            '${config.scrollPixels}',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          onTap: () async {
            final value = await showDialog<int>(
              context: context,
              builder: (context) =>
                  _ScrollPixelsDialogGlitch(scrollTitle, config.scrollPixels),
            );
            if (value != null) await save(scrollPixels: value);
          },
        ),
      ],
    );
  }
}

class _ScrollPixelsDialogGlitch extends StatefulWidget {
  const _ScrollPixelsDialogGlitch(this.title, this.initial);
  final String title;
  final int initial;

  @override
  State<_ScrollPixelsDialogGlitch> createState() =>
      _ScrollPixelsDialogGlitchState();
}

class _ScrollPixelsDialogGlitchState extends State<_ScrollPixelsDialogGlitch> {
  late final _controller = TextEditingController(text: '${widget.initial}');

  int? get _value {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null ||
        parsed < readerKeysScrollPixelsMinGlitch ||
        parsed > readerKeysScrollPixelsMaxGlitch) {
      return null;
    }
    return parsed;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ko = context.koGlitch;
    return ShioriDialog(
      title: widget.title,
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          helperText:
              '$readerKeysScrollPixelsMinGlitch–$readerKeysScrollPixelsMaxGlitch',
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) {
          final value = _value;
          if (value != null) Navigator.pop(context, value);
        },
      ),
      actions: [
        ShioriButton.quiet(
          onPressed: () => Navigator.pop(context),
          label: ko ? '취소' : 'Cancel',
        ),
        ShioriButton(
          onPressed: _value == null
              ? null
              : () => Navigator.pop(context, _value),
          label: ko ? '확인' : 'OK',
        ),
      ],
    );
  }
}
