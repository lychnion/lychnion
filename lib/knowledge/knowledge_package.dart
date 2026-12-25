import 'dart:convert';
import 'dart:typed_data';

import 'package:lychnion_format/lychnion_format.dart' show FileCaps;
import 'package:sqlite3/sqlite3.dart';

export 'source_label.dart';

import '../download/download_store.dart';
import '../util/safe_sqlite.dart';
import 'language.dart';
import 'source_label.dart';
import 'safety_line_ids.dart';

class Source {
  Source(
    this.id,
    this.title,
    this.publisher,
    this.url,
    this.licence,
    this.attribution, {
    this.region = 'JP',
    this.signer,
    this.signerKeyId,
    this.label,
  });

  /// [publisher] is the guide's author as the package names it (内閣府),
  /// which any publisher can write; [signer] is who signed the package.
  final String id, title, publisher, url, licence, attribution;

  /// The publisher that signed the package (its records' `publisher`), and
  /// the short id of its key. Null for sources not from an installed
  /// package (help, a base's answer).
  final String? signer, signerKeyId;

  /// What Lychnion's attestations say about the signer, as a base labelled it
  /// (lychnion/lychnion#119): the base's word. For sources of this
  /// device's own packages the label is looked up from [signer] when an
  /// answer is shown, so it follows the attestations the device knows.
  final SourceLabel? label;

  /// Where the source's advice applies, as an ISO 3166 code: 'JP' (Japan),
  /// 'JP-13' (Tokyo), 'GB', 'US'. More local sources rank a little higher;
  /// foreign ones are labelled (see [localityLevel]).
  final String region;
}

/// How local a source is for someone in [user] (an ISO 3166 code such as
/// 'JP' or 'JP-13'): 0 another country, 1 the same country (or another
/// region in it), 2 and more for each further level that matches.
int localityLevel(String region, String user) {
  final r = region.split('-'), u = user.split('-');
  if (r.first != u.first) return 0;
  var level = 1;
  for (var i = 1; i < r.length && i < u.length && r[i] == u[i]; i++) {
    level++;
  }
  return level;
}

/// A small nudge, never a filter: relevance decides, and between passages
/// that are about equally relevant the more local one goes first. In RRF
/// terms 3 % moves a passage up about two places per level.
double localityBoost(String region, String user) =>
    1 + 0.03 * localityLevel(region, user);

/// Country names for foreign source labels, by language.
const _countries = <String, Map<String, String>>{
  'GB': {'ja': '英国', 'en': 'UK'},
  'US': {'ja': '米国', 'en': 'US'},
  'CA': {'ja': 'カナダ', 'en': 'Canada'},
  'AU': {'ja': 'オーストラリア', 'en': 'Australia'},
  'NZ': {'ja': 'ニュージーランド', 'en': 'New Zealand'},
  'CH': {'ja': 'スイス', 'en': 'Switzerland'},
  'AT': {'ja': 'オーストリア', 'en': 'Austria'},
  'DE': {'ja': 'ドイツ', 'en': 'Germany'},
};

/// "Source from {country}" per language; other languages use English.
const _foreignLabel = <String, String Function(String)>{'ja': _ja, 'en': _en};
String _ja(String country) => '海外の資料（$country）';
String _en(String country) => 'Source from $country';

/// 「海外の資料（英国）」 / "Source from UK", or null for a local source.
String? foreignLabel(Source s, String user, {required String lang}) {
  if (localityLevel(s.region, user) > 0) return null;
  final code = s.region.split('-').first;
  final name = pick(_countries[code] ?? const <String, String>{}, lang) ?? code;
  return (_foreignLabel[lang] ?? _en)(name);
}

class Passage {
  Passage(
    this.id,
    this.source,
    this.heading,
    this.text, {
    this.original,
    this.originalHeading,
    this.texts = const {},
  });
  final int id;
  final Source source;
  final String heading, text;

  /// For a passage translated when the package was built (foreign sources):
  /// the source's own text. [text] is then our translation (not official).
  final String? original, originalHeading;

  bool get translated => original != null;

  /// Whether a reader in [lang] sees our translation of a foreign source.
  bool showsTranslation(String lang) => translated && textIn(lang) == text;

  /// The passage in other languages, made when the package was built
  /// (never by the phone model): lang → (heading, text).
  final Map<String, (String, String)> texts;

  /// The text to read for a question in [lang] ('ja', 'en').
  String textIn(String lang) => texts[lang]?.$2 ?? text;
  String headingIn(String lang) => texts[lang]?.$1 ?? heading;
}

/// A fixed safety line, quoted word for word from its source.
class Alert {
  Alert(
    this.id,
    this.source,
    this.text, {
    this.matchAll = const {},
    this.translations = const {},
  });
  final String id;
  final Source source;

  /// The official text, word for word.
  final String text;

  /// Trigger words per language: every group needs at least one word
  /// present in the question.
  final Map<String, List<List<String>>> matchAll;

  /// Our translations (not official), by language.
  final Map<String, String> translations;

  /// The text to show for [lang]: our translation if there is one, else
  /// the official text.
  String textIn(String lang) => translations[lang] ?? text;
  bool translatedFor(String lang) => translations.containsKey(lang);

  /// Whether [question] has a word from every group of one language. An
  /// empty or blank word never matches: `"".contains` is true for any
  /// question, so one empty word would put this line above every answer
  /// (lychnion/lychnion#66).
  bool matches(String question) {
    final lower = question.toLowerCase();
    bool has(String w) =>
        w.trim().isNotEmpty && (question.contains(w) || lower.contains(w));
    bool all(List<List<String>> groups) =>
        groups.isNotEmpty && groups.every((g) => g.any(has));
    return matchAll.values.any(all);
  }
}

class PackageInfo {
  const PackageInfo(
    this.id,
    this.title,
    this.version,
    this.passages, {
    this.notice = const {},
    this.name = const {},
    this.icon = '',
    this.suggestions = const {},
  });
  final String id, title, version;
  final int passages;

  /// Shown name per language (falls back to [title]), an icon name (see
  /// lib/ui/package_icons.dart) and suggested first questions per language:
  /// all from the package's manifest, so any publisher can bring them.
  final Map<String, String> name;
  final String icon;
  final Map<String, List<({String icon, String text})>> suggestions;

  String nameIn(String lang) => pick(name, lang) ?? title;
  List<({String icon, String text})> suggestionsIn(String lang) =>
      pick(suggestions, lang) ?? const [];

  /// What the package is not for, per language ('ja', 'en'): shown before
  /// people rely on it (see lib/app/notices.dart).
  final Map<String, List<String>> notice;

  List<String> noticeIn(String lang) => pick(notice, lang) ?? const [];

  /// Changes when the notice text changes, so people see it again.
  String get noticeKey => 'pkg:$id:${_fnv(jsonEncode(notice))}';
}

/// A hash that stays the same between app runs (String.hashCode may not).
String _fnv(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16);
}

/// Name, icon and suggestions from a package's meta table.
({
  Map<String, String> name,
  String icon,
  Map<String, List<({String icon, String text})>> suggestions,
})
parseLabels(Map<String, String> meta) => (
  // Copied, not cast: a wrong type is found here, not when shown.
  name: Map<String, String>.from(jsonDecode(meta['name'] ?? '{}') as Map),
  icon: meta['icon'] ?? '',
  suggestions: {
    for (final e in (jsonDecode(meta['suggestions'] ?? '{}') as Map).entries)
      e.key as String: [
        for (final s in e.value as List)
          (icon: (s as Map)['icon'] as String, text: s['text'] as String),
      ],
  },
);

/// The notice from a package's meta table. Packages built before notices
/// existed get the one from their manifest here, so the released file (and
/// its checksum in the download catalog) can stay as it is until the next
/// data release.
Map<String, List<String>> parseNotice(String? json, {String? id}) {
  final n = {
    for (final e in (jsonDecode(json ?? '{}') as Map).entries)
      e.key as String: List<String>.from(e.value as List),
  };
  return n.isEmpty ? (_noticesOfOlderPackages[id] ?? const {}) : n;
}

/// Copied from `lychnion-data/packages/<id>.json` ("notice").
const _noticesOfOlderPackages = <String, Map<String, List<String>>>{
  'jp.bousai.core': {
    'ja': ['避難するかどうかは、自治体の避難情報と気象庁の警報・注意報を優先して判断してください。'],
    'en': [
      "For evacuation, follow your city's evacuation information and the "
          "Japan Meteorological Agency's warnings first.",
    ],
  },
};

/// A knowledge package: one SQLite file built by lychnion-data/tool/build_package.py.
///
/// Small enough to keep in memory; SQLite is the file format.
class KnowledgePackage {
  KnowledgePackage._(
    this.id,
    this.title,
    this.version,
    this.sources,
    this.passages,
    this.alerts,
    this.synonyms,
    this.vectors, {
    List<PackageInfo>? parts,
    Map<String, List<String>> notice = const {},
    Map<String, String> meta = const {},
  }) : parts =
           parts ??
           [
             PackageInfo(
               id,
               title,
               version,
               passages.length,
               notice: notice,
               name: parseLabels(meta).name,
               icon: parseLabels(meta).icon,
               suggestions: parseLabels(meta).suggestions,
             ),
           ];

  final String id, title, version;

  /// The packages this one was made of (itself, unless merged).
  final List<PackageInfo> parts;
  final Map<String, Source> sources;
  final List<Passage> passages;
  final List<Alert> alerts;

  /// Words to add to a question before keyword search (飲み水 → 飲料水).
  final Map<String, List<String>> synonyms;

  /// Precomputed passage vectors per embedding model file name, in passage
  /// order (lychnion-data/tool/add_vectors.py). Saves phones from indexing the package.
  final Map<String, List<List<double>>> vectors;

  /// This package without its safety lines: for a package from a
  /// publisher the user added. Its guides are searched and quoted with
  /// their source, but only Lychnion's packages supply the fixed official
  /// safety line above an answer (lychnion/lychnion#66).
  KnowledgePackage withoutAlerts() => alerts.isEmpty
      ? this
      : KnowledgePackage._(
          id,
          title,
          version,
          sources,
          passages,
          const [],
          synonyms,
          vectors,
          parts: parts,
        );

  /// The passage [line] was taken from: the first one of its source with the
  /// line's first sentence (a line may join sentences of several passages).
  /// Null when none has it.
  Passage? passageOf(Alert line) {
    String flat(String s) => s.replaceAll(RegExp(r'\s'), '');
    final first = flat(line.text).split('。').first;
    if (first.isEmpty) return null;
    for (final p in passages) {
      // The same object, not the same id: another package may use the id too.
      if (identical(p.source, line.source) && flat(p.text).contains(first)) {
        return p;
      }
    }
    return null;
  }

  /// One package searched as a whole: all passages, sources, safety lines
  /// and synonyms together. Passage ids are renumbered so they stay unique.
  /// Shipped vectors are kept for a model only when every package has them
  /// (otherwise the app embeds the passages once and caches them).
  static KnowledgePackage merge(List<KnowledgePackage> packages) {
    if (packages.isEmpty) throw ArgumentError('no packages');
    if (packages.length == 1) return packages.first;
    final sources = <String, Source>{};
    final passages = <Passage>[];
    final synonyms = <String, List<String>>{};
    for (final pkg in packages) {
      sources.addAll(pkg.sources);
      for (final p in pkg.passages) {
        passages.add(
          Passage(
            passages.length + 1,
            p.source,
            p.heading,
            p.text,
            original: p.original,
            originalHeading: p.originalHeading,
            texts: p.texts,
          ),
        );
      }
      pkg.synonyms.forEach((word, alts) {
        final all = synonyms[word] ??= [];
        for (final a in alts) {
          if (!all.contains(a)) all.add(a);
        }
      });
    }
    final vectors = <String, List<List<double>>>{};
    bool complete(KnowledgePackage p, String key) =>
        p.vectors[key]?.length == p.passages.length;
    for (final model in packages.first.vectors.keys.where(
      (k) => !k.contains('@'),
    )) {
      if (packages.every((p) => complete(p, model))) {
        vectors[model] = [for (final p in packages) ...p.vectors[model]!];
      }
    }
    // Vectors of the texts in another language (`<model>@<lang>`) are kept
    // where some packages ship them: an empty vector stands for none, so
    // one package without them does not turn them off for all
    // (lychnion/lychnion#85).
    final textKeys = {
      for (final p in packages)
        for (final k in p.vectors.keys)
          if (k.contains('@') && vectors.containsKey(k.split('@').first)) k,
    };
    for (final key in textKeys) {
      vectors[key] = [
        for (final p in packages)
          if (complete(p, key))
            ...p.vectors[key]!
          else
            for (final _ in p.passages) const <double>[],
      ];
    }
    return KnowledgePackage._(
      [for (final p in packages) p.id].join('+'),
      [for (final p in packages) p.title].join('・'),
      [for (final p in packages) p.version].join('+'),
      sources,
      passages,
      [
        // Lines from guarded_alerts after those of all guides, not only of
        // their own: "move to a safe place" comes before "wrap up".
        for (final last in [false, true])
          for (final p in packages)
            for (final a in p.alerts)
              if (warmingLines.contains(a.id) == last) a,
      ],
      synonyms,
      vectors,
      parts: [for (final p in packages) ...p.parts],
    );
  }

  /// Only the name, version and notice of a package file (no passages).
  static PackageInfo readInfo(String path) {
    final db = _openChecked(path);
    try {
      final meta = _readMeta(db);
      final labels = _parsed('meta', () => parseLabels(meta));
      return PackageInfo(
        meta['id']!,
        meta['title'] ?? '',
        meta['version'] ?? '',
        0,
        notice: _parsed(
          'meta notice',
          () => parseNotice(meta['notice'], id: meta['id']),
        ),
        name: labels.name,
        icon: labels.icon,
        suggestions: labels.suggestions,
      );
    } on SqliteException catch (e) {
      // A damaged page that quick_check did not look at.
      throw FormatException('$path: ${e.message}');
    } finally {
      db.close();
    }
  }

  /// Copies a bundled package out of the assets (SQLite needs a real file) and loads it.
  static Future<KnowledgePackage> fromAsset(String name) async {
    final store = await DownloadStore.instance();
    return open(await store.copyBundled('packages', name));
  }

  /// Opens the package file with the checks of lychnion/lychnion#115:
  /// any publisher the user added can ship one.
  static Database _openChecked(String path) => openPackageSqlite(
    path,
    maxBytes: PackageLimits.fileBytes,
    tables: const {
      'meta': {'key', 'value'},
      'sources': {'id', 'title', 'publisher', 'url', 'licence', 'attribution'},
      'passages': {'id', 'source_id', 'heading', 'text'},
      'alerts': {'id', 'source_id', 'text', 'match_all'},
    },
    optionalTables: const {
      'guarded_alerts': {'id', 'source_id', 'text', 'match_all'},
      'passage_texts': {'passage_id', 'lang', 'heading', 'text'},
      'vectors': {'model', 'passage_id', 'vec'},
    },
  );

  static Map<String, String> _readMeta(Database db) {
    checkRowCount(db, 'meta', PackageLimits.metaRows);
    final meta = {
      for (final r in db.select('SELECT key, value FROM meta'))
        r.text('key', max: 100): r.text('value', max: PackageLimits.metaValue),
    };
    if ((meta['id'] ?? '').isEmpty) throw const FormatException('meta: no id');
    return meta;
  }

  /// [signer] and [signerKeyId]: who signed the package (see
  /// [Source.signer]). Throws a [FormatException] for a file that is not a
  /// package, is damaged, or holds more than [PackageLimits] allow.
  static KnowledgePackage open(
    String path, {
    String? signer,
    String? signerKeyId,
  }) {
    final db = _openChecked(path);
    try {
      final meta = _readMeta(db);
      // The constructor reads the labels again, without these checks.
      _parsed('meta', () => parseLabels(meta));
      checkRowCount(db, 'sources', PackageLimits.sources);
      checkRowCount(db, 'passages', PackageLimits.passages);
      final guarded = hasTable(db, 'guarded_alerts');
      checkRowCount(db, 'alerts', PackageLimits.alerts);
      if (guarded) {
        // Both tables together.
        final n = db.select('SELECT count(*) AS n FROM alerts').first['n'];
        checkRowCount(db, 'guarded_alerts', PackageLimits.alerts - (n as int));
      }
      final rows = db.select(
        selectColumns(db, 'sources', const [
          'id',
          'title',
          'publisher',
          'url',
          'licence',
          'attribution',
          'region',
        ]),
      );
      final sources = <String, Source>{
        for (final r in rows)
          r.text('id', max: PackageLimits.sourceField): Source(
            r.text('id', max: PackageLimits.sourceField),
            r.text('title', max: PackageLimits.sourceField),
            r.text('publisher', max: PackageLimits.sourceField),
            r.text('url', max: PackageLimits.sourceField),
            r.text('licence', max: PackageLimits.sourceField),
            r.text('attribution', max: PackageLimits.sourceField),
            // Packages built before regions existed are Japanese.
            region: r.textOrNull('region', max: 20) ?? 'JP',
            signer: signer,
            signerKeyId: signerKeyId,
          ),
      };
      Source sourceOf(Row r) =>
          sources[r.text('source_id', max: PackageLimits.sourceField)] ??
          (throw FormatException('no source ${r['source_id']}'));
      // Packages built before translations existed have no original or
      // original_heading: textOrNull reads them as null.
      final passageRows = db.select(
        '${selectColumns(db, 'passages', const ['id', 'source_id', 'heading', 'text', 'original', 'original_heading'])} ORDER BY id',
      );
      // Texts in other languages (lychnion-data/tool/add_translations.py), and for a
      // translated foreign source its original, in the package language.
      final texts = <int, Map<String, (String, String)>>{};
      if (hasTable(db, 'passage_texts')) {
        checkRowCount(db, 'passage_texts', PackageLimits.passageTexts);
        for (final r in db.select(
          selectColumns(db, 'passage_texts', const [
            'passage_id',
            'lang',
            'heading',
            'text',
          ]),
        )) {
          (texts[r.integer('passage_id', min: 0, max: PackageLimits.maxId)] ??=
              {})[r.text('lang', max: 20)] = (
            r.textOrNull('heading', max: PackageLimits.heading) ?? '',
            r.text('text', max: PackageLimits.passageText),
          );
        }
      }
      final language = meta['language'] ?? 'ja';
      var lastId = -1;
      final passages = <Passage>[];
      for (final r in passageRows) {
        final id = r.integer('id', min: 0, max: PackageLimits.maxId);
        // ORDER BY id: equal ids would be one passage twice.
        if (id <= lastId) throw FormatException('passage $id twice');
        lastId = id;
        final original = r.textOrNull(
          'original',
          max: PackageLimits.passageText,
        );
        final originalHeading = r.textOrNull(
          'original_heading',
          max: PackageLimits.heading,
        );
        passages.add(
          Passage(
            id,
            sourceOf(r),
            r.textOrNull('heading', max: PackageLimits.heading) ?? '',
            r.text('text', max: PackageLimits.passageText),
            original: original,
            originalHeading: originalHeading,
            texts: {
              if (original != null) language: (originalHeading ?? '', original),
              ...?texts[id],
            },
          ),
        );
      }
      List<List<String>> groups(Object? json) => _parsed(
        'alert words',
        () => [
          for (final g in jsonDecode(json as String? ?? '[]') as List)
            List<String>.from(g as List),
        ],
      );
      List<Alert> alertsIn(String table) {
        final columns = selectColumns(db, table, const [
          'id',
          'source_id',
          'text',
          'match_all',
          'text_en',
          'match_all_en',
        ]);
        return [
          // In the order the guide stores them: every matching line is shown,
          // the most urgent first (carbon monoxide before heat stroke).
          // Without ORDER BY, SQLite may follow an index. A table made
          // WITHOUT ROWID has no stored order to keep, but must still open.
          for (final r in db.select(
            hasRowid(db, table) ? '$columns ORDER BY rowid' : columns,
          ))
            Alert(
              r.text('id', max: PackageLimits.sourceField),
              sourceOf(r),
              r.text('text', max: PackageLimits.alertText),
              // The package language's trigger words, plus English ones.
              matchAll: {
                meta['language'] ?? 'ja': groups(
                  r.textOrNull('match_all', max: PackageLimits.alertWords),
                ),
                'en': groups(
                  r.textOrNull('match_all_en', max: PackageLimits.alertWords),
                ),
              },
              translations: {
                'en': ?r.textOrNull('text_en', max: PackageLimits.alertText),
              },
            ),
        ];
      }

      final alerts = [
        ...alertsIn('alerts'),
        // Lines that could harm without a rule of the app. Those it has no
        // rule for are left out: a newer app knows them.
        if (guarded)
          for (final a in alertsIn('guarded_alerts'))
            if (warmingLines.contains(a.id)) a,
      ];
      final synonyms = _parsed(
        'meta synonyms',
        () => {
          for (final e in (jsonDecode(meta['synonyms'] ?? '{}') as Map).entries)
            e.key as String: List<String>.from(e.value as List),
        },
      );
      final vectors = <String, List<List<double>>>{};
      var floats = 0;
      if (hasTable(db, 'vectors')) {
        // At most one vector per passage and model.
        checkRowCount(
          db,
          'vectors',
          PackageLimits.vectorModels * passages.length,
        );
        for (final r in db.select(
          'SELECT model, vec FROM vectors ORDER BY model, passage_id',
        )) {
          final model = r.text('model', max: 200);
          final bytes = r.blob('vec', max: PackageLimits.vectorBytes);
          if (!vectors.containsKey(model) &&
              vectors.length == PackageLimits.vectorModels) {
            throw const FormatException('vectors: too many models');
          }
          final list = vectors[model] ??= [];
          // Each value becomes a Dart double: the total is capped, not only
          // each vector.
          floats += bytes.length ~/ 4;
          if (floats > PackageLimits.vectorFloats) {
            throw const FormatException('vectors: too many values');
          }
          if (bytes.isEmpty || bytes.length % 4 != 0) {
            throw const FormatException('vectors: not float32 values');
          }
          if (list.isNotEmpty && list.first.length * 4 != bytes.length) {
            throw FormatException('vectors of $model differ in length');
          }
          if (list.length >= passages.length) {
            throw FormatException('vectors: more for $model than passages');
          }
          // Copied value by value: a blob need not be 4-byte aligned. Kept
          // as float32, 4 bytes a value, not as boxed doubles.
          final data = ByteData.sublistView(bytes);
          final v = Float32List(bytes.length ~/ 4);
          for (var i = 0; i < v.length; i++) {
            v[i] = data.getFloat32(i * 4, Endian.little);
          }
          if (!v.every((x) => x.isFinite)) {
            throw FormatException('vectors of $model: not a number');
          }
          list.add(v);
        }
      }
      return KnowledgePackage._(
        meta['id']!,
        meta['title'] ?? '',
        meta['version'] ?? '',
        sources,
        passages,
        alerts,
        synonyms,
        vectors,
        notice: _parsed(
          'meta notice',
          () => parseNotice(meta['notice'], id: meta['id']),
        ),
        meta: meta,
      );
    } on SqliteException catch (e) {
      // A damaged page that quick_check did not look at.
      throw FormatException('$path: ${e.message}');
    } finally {
      db.close();
    }
  }
}

/// [f] reading JSON from a package: JSON of the wrong shape is a
/// [FormatException] like broken JSON, not a cast error.
T _parsed<T>(String what, T Function() f) {
  try {
    return f();
  } on TypeError {
    throw FormatException('$what: JSON of the wrong shape');
  } on FormatException catch (e) {
    throw FormatException('$what: ${e.message}');
  }
}

/// Limits for a knowledge package file (lychnion/lychnion#115). Far above
/// what real packages hold (jp.bousai.core: 148 passages of at most 437
/// characters, 18 sources, 7 safety lines, 1.9 MB with two sets of
/// vectors), yet low enough that a crafted file cannot make the app build
/// millions of objects or keep a huge text.
abstract final class PackageLimits {
  static const fileBytes = FileCaps.guide;
  static const metaRows = 200, metaValue = 64 << 10;
  static const sources = 5000, sourceField = 4000;
  static const passages = 50000, passageText = 50000, heading = 1000;
  static const passageTexts = 400000;
  static const alerts = 500, alertText = 4000, alertWords = 16000;
  static const vectorModels = 8, vectorBytes = 4 * 8192;

  /// All vector values together, kept as float32 (64 MB at most, the
  /// file limit): jp.bousai.core has 2 × 148 × 768. Enough for 10,000
  /// passages with two models of 768 values.
  static const vectorFloats = 16000000;

  /// Passage ids fit in 32 bits: the app keeps them in maps and lists.
  static const maxId = 0x7fffffff;
}
