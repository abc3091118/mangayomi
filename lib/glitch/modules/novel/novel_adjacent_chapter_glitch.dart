part of '../../../modules/novel/novel_reader_view.dart';

class _NovelAdjacentChapterGlitch extends ConsumerStatefulWidget {
  const _NovelAdjacentChapterGlitch({
    super.key,
    required this.chapter,
    required this.revision,
    required this.width,
    required this.height,
    required this.pageBuilder,
  });
  final Chapter chapter;
  final Object revision;
  final double width, height;
  final Widget Function(String, EpubNovel?) pageBuilder;

  @override
  ConsumerState<_NovelAdjacentChapterGlitch> createState() =>
      _NovelAdjacentChapterStateGlitch();
}

class _NovelAdjacentChapterStateGlitch
    extends ConsumerState<_NovelAdjacentChapterGlitch> {
  final _controller = NovelPaginationControllerGlitch();
  final _index = _NovelTtsIndexGlitch();
  Object? _requested;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prepared = ref.watch(novelPreparedChapterProviderGlitch);
    final data = ref.watch(
      novelChapterContentProviderGlitch(widget.chapter.id!),
    );
    final body = data.asData?.value;
    if (body == null) return const SizedBox.shrink();
    return NovelTranslateViewGlitch(
      chapter: widget.chapter,
      html: body.$1,
      background: true,
      builder: (html) {
        if (html == null) return const SizedBox.shrink();
        final indexed = _index.read(html).$1;
        final key = (widget.chapter.id, indexed, widget.revision);
        if (_requested != key) {
          _requested = key;
          _controller.request(
            context: context,
            prepared: prepared.pagesFor(key),
            html: indexed,
            width: widget.width,
            height: widget.height,
            reportErrors: false,
            pageBuilder: (page) => widget.pageBuilder(page, body.$2),
            onComplete: (result) {
              if (mounted && _requested == key && result.totalBlocks > 0) {
                prepared.savePages(key, result);
              }
            },
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}
