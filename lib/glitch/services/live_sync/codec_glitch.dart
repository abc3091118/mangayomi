import 'package:mangayomi/glitch/services/live_sync/local_settings_glitch.dart';

import 'dart:convert';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/glitch/models/live_sync_record_glitch.dart';
import 'package:mangayomi/glitch/services/live_sync/account_glitch.dart';
import 'package:mangayomi/glitch/repositories/live_sync_journal_glitch.dart';
import 'package:mangayomi/glitch/services/live_sync/app_settings_glitch.dart';
import 'package:mangayomi/glitch/utils/custom_cover_glitch.dart';
import 'package:mangayomi/models/manga.dart';

Map<String, dynamic> liveSyncMapGlitch(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};

String liveSyncIdentityKeyGlitch(Map<String, dynamic> entity) => jsonEncode({
  'kind': entity['kind'],
  if (entity.containsKey('source_key')) 'source_key': entity['source_key'],
  if (entity.containsKey('work_url')) 'work_url': entity['work_url'],
  'url': entity['url'],
});

bool liveSyncStateMatchesGlitch(
  Map<String, dynamic> state,
  Map<String, dynamic> entity,
) => [state['entity'], ...?state['aliases'] as List?].any(
  (candidate) =>
      liveSyncIdentityKeyGlitch(liveSyncMapGlitch(candidate)) ==
      liveSyncIdentityKeyGlitch(entity),
);

const _hostBytesGlitch = "-_.~!\$&'()*+,;=:[]<>\"";

bool _alnumGlitch(int b) =>
    (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122);

int _hexGlitch(int b) => b >= 48 && b <= 57
    ? b - 48
    : b >= 65 && b <= 70
    ? b - 55
    : b >= 97 && b <= 102
    ? b - 87
    : -1;

List<int>? _unescapeGlitch(String text, bool host) {
  final bytes = utf8.encode(text);
  final result = <int>[];
  for (var i = 0; i < bytes.length;) {
    if (bytes[i] != 37) {
      result.add(bytes[i++]);
      continue;
    }
    if (i + 3 > bytes.length) return null;
    final hi = _hexGlitch(bytes[i + 1]);
    final lo = _hexGlitch(bytes[i + 2]);
    if (hi < 0 || lo < 0) return null;
    final c = hi * 16 + lo;
    if (host && c < 128 && c != 37) return null;
    result.add(c);
    i += 3;
  }
  return result;
}

String _escapedGlitch(List<int> bytes, String allowed) {
  final result = StringBuffer();
  for (final b in bytes) {
    if (_alnumGlitch(b) || allowed.codeUnits.contains(b)) {
      result.writeCharCode(b);
    } else {
      result.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return result.toString();
}

String? _text(List<int>? bytes) {
  if (bytes == null) return null;
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}

String? serverLiveSyncURLGlitch(String raw) {
  if (raw.isEmpty ||
      utf8.encode(raw).length > 4096 ||
      raw.contains(RegExp(r'[\r\n\x00]'))) {
    return null;
  }
  if (RegExp(r'^[0-9]+$').hasMatch(raw)) return raw;
  final hash = raw.indexOf('#');
  if (hash >= 0) {
    if (_unescapeGlitch(raw.substring(hash + 1), false) == null) return null;
    raw = raw.substring(0, hash);
  }
  if (raw.codeUnits.any((c) => c < 32 || c == 127)) return null;
  var prefix = '';
  var rest = raw;
  if (!raw.startsWith('/') || raw.startsWith('//')) {
    final split = raw.indexOf('://');
    if (split < 0) return null;
    final scheme = raw.substring(0, split).toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
    rest = raw.substring(split + 3);
    final slash = rest.indexOf(RegExp('[/?]'));
    final authority = slash < 0 ? rest : rest.substring(0, slash);
    rest = slash < 0 ? '' : rest.substring(slash);
    if (authority.isEmpty ||
        utf8
            .encode(authority)
            .any(
              (b) =>
                  b < 128 &&
                  !_alnumGlitch(b) &&
                  !_hostBytesGlitch.codeUnits.contains(b) &&
                  b != 37,
            )) {
      return null;
    }
    String? host;
    String port;
    if (authority.startsWith('[')) {
      final close = authority.lastIndexOf(']');
      if (close < 0) return null;
      final tail = authority.substring(close + 1);
      if (tail.isNotEmpty && !tail.startsWith(':')) return null;
      port = tail.isEmpty ? '' : tail.substring(1);
      final inner = authority.substring(1, close);
      try {
        Uri.parseIPv6Address(inner.split('%25').first);
      } on FormatException {
        return null;
      }
      host = _text(_unescapeGlitch(inner, true));
      if (host != null) host = '[$host]';
    } else {
      if (authority.contains('[') || authority.contains(']')) return null;
      final colon = authority.indexOf(':');
      port = colon < 0 ? '' : authority.substring(colon + 1);
      host = _text(
        _unescapeGlitch(
          colon < 0 ? authority : authority.substring(0, colon),
          true,
        ),
      );
    }
    if (host == null || host.isEmpty || !RegExp(r'^[0-9]*$').hasMatch(port)) {
      return null;
    }
    if ((scheme == 'http' && port == '80') ||
        (scheme == 'https' && port == '443')) {
      port = '';
    }
    prefix =
        '$scheme://${_escapedGlitch(utf8.encode(host.toLowerCase()), _hostBytesGlitch)}${port.isEmpty ? '' : ':$port'}';
  }
  final mark = rest.indexOf('?');
  var path = mark < 0 ? rest : rest.substring(0, mark);
  final decoded = _unescapeGlitch(path, false);
  if (decoded == null) return null;
  if (!utf8
      .encode(path)
      .every(
        (b) =>
            _alnumGlitch(b) || "-_.~\$&+,:;=@/!()*'[]%".codeUnits.contains(b),
      )) {
    path = _escapedGlitch(decoded, '-_.~\$&+,:;=@/');
  }
  return '$prefix$path${mark < 0 ? '' : rest.substring(mark)}';
}

String? lenientLiveSyncURLGlitch(String raw) {
  final strict = serverLiveSyncURLGlitch(raw);
  if (strict != null) return strict;
  if (raw.isEmpty || utf8.encode(raw).length > 4096) return null;
  final units = raw.codeUnits;
  final fixed = StringBuffer();
  for (var i = 0; i < units.length; i++) {
    final c = units[i];
    final escape =
        i + 2 < units.length &&
        _hexGlitch(units[i + 1]) >= 0 &&
        _hexGlitch(units[i + 2]) >= 0;
    if (c < 32 || c == 127 || (c == 37 && !escape)) {
      fixed.write('%${c.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    } else {
      fixed.writeCharCode(c);
    }
  }
  final text = fixed.toString();
  if (utf8.encode(text).length > 4096) return null;
  return serverLiveSyncURLGlitch(text) ?? text;
}

String? legacyLiveSyncURLGlitch(String value) {
  if (RegExp(r'^[0-9]+$').hasMatch(value) && value.length <= 4096) return value;
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.userInfo.isNotEmpty ||
      RegExp(r'%(?![0-9a-fA-F]{2})|[\x00-\x1f]').hasMatch(value) ||
      (uri.hasAuthority &&
          (uri.host.isEmpty || !['http', 'https'].contains(uri.scheme))) ||
      (!uri.hasAuthority &&
          (!value.startsWith('/') || value.startsWith('//')))) {
    return null;
  }
  var suffix = value.split('#').first;
  if (uri.hasAuthority) {
    final authority = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://[^/?#]*')
        .firstMatch(suffix);
    if (authority == null) return null;
    suffix = suffix.substring(authority.end);
  }
  final query = suffix.indexOf('?');
  final path = query < 0 ? suffix : suffix.substring(0, query);
  final encoded = path.runes
      .map(
        (rune) => rune >= 128 || rune == 32
            ? Uri.encodeComponent(String.fromCharCode(rune))
            : String.fromCharCode(rune),
      )
      .join();
  return '${uri.hasAuthority ? uri.origin : ''}$encoded${query < 0 ? '' : suffix.substring(query)}';
}

String normalizeLiveSyncURLGlitch(String value, {bool lenient = false}) =>
    legacyLiveSyncURLGlitch(value) ??
    (lenient ? lenientLiveSyncURLGlitch(value) : null) ??
    (throw const LiveSyncErrorGlitch('invalid_identity'));

class LiveSyncCodecGlitch {
  LiveSyncCodecGlitch(this.journal);
  final LiveSyncJournalGlitch journal;
  Map<String, dynamic> local(String key) {
    final record = journal.getSync('local', key);
    if (record == null) {
      throw LiveSyncErrorGlitch('missing_local_identity', missingLocalKey: key);
    }
    return liveSyncMapGlitch(jsonDecode(record.data));
  }

  Map<String, dynamic> value(String key) =>
      liveSyncMapGlitch(local(key)['value']);

  Map<String, dynamic> identity(String key, [Map<String, dynamic>? raw]) {
    raw ??= value(key);
    final lenient = journal.lenientIdentities;
    switch (key.split('/').first) {
      case 'work':
        final source = value('source/${raw['sourceId']}');
        return {
          'kind': 'work',
          'source_key': jsonEncode([
            source['language'],
            source['repo'] ?? 'builtin',
            '${source['id']}',
            source['lang'] ?? raw['lang'] ?? '',
          ]),
          'url': normalizeLiveSyncURLGlitch(
            raw['link'] as String? ?? '',
            lenient: lenient,
          ),
        };
      case 'chapter':
        var work = identity('work/${raw['mangaId']}');
        final savedWork = journal.getSync('remote', 'work/${raw['mangaId']}');
        final workState = savedWork == null
            ? <String, dynamic>{}
            : liveSyncMapGlitch(jsonDecode(savedWork.data));
        final canonical = liveSyncMapGlitch(workState['entity']);
        if (canonical['source_key'] == work['source_key']) work = canonical;
        return {
          'kind': 'chapter',
          'source_key': work['source_key'],
          'work_url': work['url'],
          'url': normalizeLiveSyncURLGlitch(
            raw['url'] as String? ?? '',
            lenient: lenient,
          ),
        };
      case 'history':
        return identity('chapter/${raw['chapterId']}');
      case 'category':
        return {'kind': 'category', 'url': local(key)['identity']};
      case 'settings':
        return {'kind': 'settings', 'url': key.split('/').last};
      default:
        throw const LiveSyncErrorGlitch('invalid_identity');
    }
  }

  Map<String, dynamic> fields(
    String key,
    Map<String, dynamic> raw,
    Map<String, dynamic> basis,
  ) {
    String text(String name) => '${raw[name] ?? ''}';
    switch (key.split('/').first) {
      case 'work':
        final source = value('source/${raw['sourceId']}');
        return {
          'metadata': {
            'name': text('name'),
            'image_url': text('imageUrl'),
            'description': text('description'),
            'author': text('author'),
            'artist': text('artist'),
            'status': raw['status'] ?? 5,
            'item_type': [
              'manga',
              'anime',
              'novel',
            ][raw['itemType'] as int? ?? 0],
            'genres': raw['genre'] ?? [],
            'source_id': text('sourceId'),
            'source_name': text('source'),
            'source_lang': text('lang'),
            'source_repo': source['repo'] ?? '',
            'date_added': text('dateAdded'),
          },
          'favorite': raw['favorite'] == true,
          if ((raw['cover'] ?? '') != '' ||
              (liveSyncMapGlitch(
                        liveSyncMapGlitch(basis['fields'])['cover'],
                      )['value'] ??
                      '') !=
                  '')
            'cover': raw['cover'] ?? '',
          'categories': [
            for (final id in raw['categories'] as List? ?? [])
              if (journal.getSync('local', 'category/$id') != null ||
                  journal.db.categorys.getSync(id as int) != null)
                local('category/$id')['identity'],
          ],
          if ((raw['lastRead'] as int? ?? 0) > 0)
            'history': {'at': text('lastRead'), 'chapter_url': ''},
        };
      case 'chapter':
        final work = value('work/${raw['mangaId']}');
        final type = work['itemType'] as int? ?? 0;
        final rawPosition = double.tryParse(text('lastPageRead')) ?? 0;
        if (!rawPosition.isFinite) {
          throw const LiveSyncErrorGlitch('invalid_progress');
        }
        final position = max(
          0,
          type == 2 ? (rawPosition * 1000000).round() : rawPosition.round(),
        );
        final total = type == 2
            ? 1000000
            : type == 1
            ? max(position, int.tryParse(text('duration')) ?? 0)
            : 0;
        return {
          'metadata': {
            'name': text('name'),
            'date_upload': text('dateUpload'),
            'scanlator': text('scanlator'),
            'thumbnail_url': text('thumbnailUrl'),
            'description': text('description'),
          },
          'bookmark': raw['isBookmarked'] == true,
          'read_state': {
            'read': raw['isRead'] == true,
            'generation': basis['read_generation'] ?? '1',
          },
          if (text('lastPageRead').isNotEmpty)
            'progress': {
              'kind': ['page', 'milliseconds', 'text'][type],
              'position': type == 2 ? min(position, total) : position,
              'total': total,
            },
        };
      case 'history':
        return {
          'history': {
            'at': text('date'),
            'reading_seconds': raw['readingTimeSeconds'] ?? 0,
          },
        };
      case 'category':
        return {
          'metadata': {
            'name': text('name'),
            'position': max(0, raw['pos'] as int? ?? 0),
            'hidden': raw['hide'] == true,
            'update': raw['shouldUpdate'] != false,
            'item_type': [
              'manga',
              'anime',
              'novel',
            ][raw['forItemType'] as int? ?? 0],
          },
        };
      case 'settings':
        if (key == 'settings/glitch') {
          return {
            if (journal.clientSettings &&
                !raw.containsKey('client.video_enhance') &&
                raw['video_enhance'] is Map &&
                raw['video_enhance']['overlay'] is bool)
              'preference.client.video_enhance': {
                'value': {'overlay': raw['video_enhance']['overlay']},
              },
            for (final entry in raw.entries)
              if (!liveSyncLocalSettingGlitch(entry.key) &&
                  entry.key != 'video_enhance' &&
                  validLiveSyncSettingGlitch(entry.key, entry.value))
                'preference.${entry.key}': {'value': entry.value},
          };
        }
        if (journal.groupedReaderSettings) return {};
        return {
          'preference.reader_mode': {'value': raw['defaultReaderMode'] ?? 0},
          'preference.scale_type': {'value': raw['scaleType'] ?? 0},
          'preference.show_page_number': {
            'value': raw['showPagesNumber'] != false,
          },
        };
      default:
        throw const LiveSyncErrorGlitch('invalid_identity');
    }
  }

  Map<String, dynamic> prepare(LiveSyncRecordGlitch record) {
    final event = liveSyncMapGlitch(jsonDecode(record.data));
    if (record.sealed) {
      final mutations = event['mutations'] as List;
      final acknowledged = (event['acks'] as List? ?? const []).length;
      final hasOverlay = mutations
          .skip(acknowledged)
          .any((m) => m['field'] == 'preference.client.video_enhance');
      event['mutations'] = [
        ...mutations.take(acknowledged),
        for (final mutation in mutations.skip(acknowledged))
          if (!liveSyncLocalMutationGlitch(
            mutation as Map,
            mutation['entity'] as Map,
          ))
            mutation
          else if (!hasOverlay &&
              journal.clientSettings &&
              mutation['field'] == 'preference.video_enhance' &&
              mutation['operation'] == 'set' &&
              mutation['value'] is Map &&
              mutation['value']['value'] is Map &&
              mutation['value']['value']['overlay'] is bool)
            {
              ...liveSyncMapGlitch(mutation),
              'id': '${mutation['id']}-overlay',
              'field': 'preference.client.video_enhance',
              'base_revision':
                  liveSyncMapGlitch(
                    liveSyncMapGlitch(
                      liveSyncMapGlitch(event['basis'])['fields'],
                    )['preference.client.video_enhance'],
                  )['revision'] ??
                  '0',
              'value': {
                'value': {'overlay': mutation['value']['value']['overlay']},
              },
            },
      ];
      return event;
    }
    final raw = liveSyncMapGlitch(event['after']);
    var entity = identity(record.entity, raw);
    var before = liveSyncMapGlitch(event['before']);
    var basis = liveSyncMapGlitch(event['basis']);
    if (record.entity.startsWith('history/')) {
      final chapter = journal.getSync('remote', 'chapter/${raw['chapterId']}');
      basis = chapter == null
          ? {}
          : liveSyncMapGlitch(jsonDecode(chapter.data));
      if (!liveSyncStateMatchesGlitch(basis, entity)) {
        basis = {};
      }
      if (before['chapterId'] != raw['chapterId']) before = {};
    }
    final original = liveSyncMapGlitch(basis['entity']);
    if (original.isNotEmpty &&
        (event['reset_identity'] == true ||
            entity['kind'] != original['kind'] ||
            entity['source_key'] != original['source_key'] ||
            entity['work_url'] != original['work_url']) &&
        !liveSyncStateMatchesGlitch(basis, entity)) {
      basis = {};
      before = {};
      event['predecessor'] = null;
    }
    final workGeneration =
        event['work_generation'] ?? basis['work_generation'] ?? '1';
    final newParent =
        basis['work_generation'] != null &&
        basis['work_generation'] != workGeneration;
    if (newParent) basis = {};
    event['basis'] = basis;
    final readd = event['readd'] == true && basis['deleted'] == true;
    final generation = readd
        ? '${BigInt.parse(basis['generation'] as String) + BigInt.one}'
        : basis['generation'] ?? '1';
    Map<String, dynamic>? alias;
    final existing = liveSyncMapGlitch(basis['entity']);
    if (existing.isNotEmpty &&
        liveSyncIdentityKeyGlitch(existing) !=
            liveSyncIdentityKeyGlitch(entity)) {
      if (entity['kind'] != existing['kind'] ||
          entity['source_key'] != existing['source_key'] ||
          entity['work_url'] != existing['work_url']) {
        throw const LiveSyncErrorGlitch('identity_changed');
      }
      final aliases = basis['aliases'] as List? ?? [];
      if (!aliases.any(
        (a) =>
            liveSyncIdentityKeyGlitch(liveSyncMapGlitch(a)) ==
            liveSyncIdentityKeyGlitch(entity),
      )) {
        alias = entity;
      }
      entity = existing;
    }
    final current = fields(record.entity, raw, {
      ...basis,
      if (readd)
        'read_generation':
            '${BigInt.parse(basis['read_generation'] as String) + BigInt.one}',
    });
    final prior =
        (readd ||
            before.isEmpty ||
            newParent ||
            (basis.isEmpty && event['predecessor'] == null))
        ? <String, dynamic>{}
        : fields(record.entity, before, basis);
    final versions = liveSyncMapGlitch(basis['fields']);
    final mutations = <Map<String, dynamic>>[];
    void add(String field, String operation, Object? value) {
      mutations.add({
        'id': '${event['id']}-${mutations.length}',
        'device_seq': '${record.id * 1024 + mutations.length + 1}',
        'entity': entity,
        'generation': operation == 'readd' ? basis['generation'] : generation,
        if (entity['kind'] == 'chapter') 'work_generation': workGeneration,
        'field': field,
        'base_revision': field == 'lifecycle'
            ? basis['lifecycle_revision'] ?? '0'
            : readd
            ? '0'
            : liveSyncMapGlitch(versions[field])['revision'] ?? '0',
        'operation': operation,
        if (operation == 'set' || operation == 'alias')
          'value': field == 'cover'
              ? liveSyncCoverEncodeGlitch(
                  journal.db.mangas.getSync(raw['id'] as int)?.customCoverImage,
                )
              : value,
      });
    }

    if (alias != null && event['deleted'] != true && basis['deleted'] != true) {
      add('lifecycle', 'alias', alias);
    }
    if (event['deleted'] == true) {
      if (record.entity.startsWith('history/')) {
        add('history', 'set', {'at': '', 'reading_seconds': 0});
      } else if (basis.isNotEmpty) {
        add('lifecycle', 'delete', null);
      }
    } else if (basis['deleted'] == true && !readd) {
      throw const LiveSyncErrorGlitch('stale_deleted');
    } else {
      if (readd) add('lifecycle', 'readd', null);
      for (final entry in current.entries) {
        if (record.entity == 'settings/glitch' &&
            const DeepCollectionEquality().equals(
              entry.value,
              liveSyncMapGlitch(versions[entry.key])['value'],
            )) {
          continue;
        }
        if (basis.isEmpty &&
            before['isRead'] != true &&
            raw['isRead'] != true &&
            entry.key == 'read_state') {
          continue;
        }
        if (jsonEncode(entry.value) != jsonEncode(prior[entry.key])) {
          add(entry.key, 'set', entry.value);
        }
      }
    }
    final target = record.entity.startsWith('history/')
        ? 'chapter/${raw['chapterId']}'
        : record.entity;
    journal.records.putSync(
      journal.row('mapping', liveSyncIdentityKeyGlitch(entity), target),
    );
    event['mutations'] = mutations;
    return event;
  }
}
