import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:makoto/makoto.dart';
import 'package:mangayomi/glitch/providers/player_input_glitch.dart';
import 'package:mangayomi/glitch/utils/toast_glitch.dart';

class PlayerInputTilesGlitch extends ConsumerWidget {
  const PlayerInputTilesGlitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ko = context.koGlitch;
    final value =
        ref.watch(playerInputProviderGlitch).asData?.value ??
        PlayerInputGlitch.current;
    Future<void> save({bool? clickControls, int? seekSeconds}) async {
      try {
        await ref
            .read(playerInputProviderGlitch.notifier)
            .set(clickControls: clickControls, seekSeconds: seekSeconds);
      } catch (_) {
        if (context.mounted) toastSaveFailedGlitch(context);
      }
    }

    return Column(
      children: [
        ShioriSwitchRow(
          title: ko ? '클릭으로 컨트롤 표시' : 'Show controls on click',
          value: value.clickControls,
          onChanged: (v) => save(clickControls: v),
        ),
        ShioriSettingRow(
          title: ko ? '방향키 탐색 간격' : 'Arrow key seek interval',
          trailing: Text(
            ko ? '${value.seekSeconds}초' : '${value.seekSeconds} s',
          ),
          onTap: () async {
            final seconds = await showDialog<int>(
              context: context,
              builder: (_) => _SeekSecondsDialogGlitch(value.seekSeconds),
            );
            if (seconds != null && context.mounted) {
              await save(seekSeconds: seconds);
            }
          },
        ),
      ],
    );
  }
}

class _SeekSecondsDialogGlitch extends StatefulWidget {
  const _SeekSecondsDialogGlitch(this.initial);
  final int initial;

  @override
  State<_SeekSecondsDialogGlitch> createState() =>
      _SeekSecondsDialogGlitchState();
}

class _SeekSecondsDialogGlitchState extends State<_SeekSecondsDialogGlitch> {
  late final _controller = TextEditingController(text: '${widget.initial}');

  int? get _value {
    final parsed = int.tryParse(_controller.text.trim());
    return validPlayerSeekSecondsGlitch(parsed) ? parsed : null;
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
      title: ko ? '방향키 탐색 간격' : 'Arrow key seek interval',
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          helperText: ko
              ? '1–$playerSeekMaxSecondsGlitch초'
              : '1–$playerSeekMaxSecondsGlitch s',
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) {
          if (_value != null) Navigator.pop(context, _value);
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
