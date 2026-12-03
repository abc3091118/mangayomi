import 'package:isar_community/isar.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/models/manga.dart';

Future<Manga?> browseIdentityGlitch(Manga manga) async {
  final link = manga.link;
  if (link == null || link.isEmpty || manga.source == 'local') return null;
  return isar.mangas
      .filter()
      .linkEqualTo(link)
      .langEqualTo(manga.lang)
      .itemTypeEqualTo(manga.itemType)
      .group(
        (q) => manga.sourceId == null
            ? q.sourceIdIsNull().sourceEqualTo(manga.source)
            : q
                  .sourceIdEqualTo(manga.sourceId)
                  .or()
                  .group((q) => q.sourceIdIsNull().sourceEqualTo(manga.source)),
      )
      .sortByLastReadDesc()
      .findFirst();
}
