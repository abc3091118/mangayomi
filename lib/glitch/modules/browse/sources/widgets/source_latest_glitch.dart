import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/repositories/source_repository.dart';

void openSourceLatestGlitch(
  BuildContext context,
  Source source,
  ItemType type,
) {
  if (source.name != 'local' || source.lang != '') {
    sourceRepository.markLastUsed(type, source.id);
  }
  context.push('/mangaHome', extra: (source, true));
}
