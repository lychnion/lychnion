import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import 'shapes.dart';

// Reads a guide file the way the Lychnion app does when it loads it
// (KnowledgePackage.open, lib/knowledge/knowledge_package.dart): the meta,
// sources, passages, alerts and guarded_alerts tables with the same types
// and JSON shapes, every passage and alert with its source. lychnion-studio checks
// what it builds with it, and the desktop app before it signs a guide.

/// What the app needs to use the guide.
class GuideSummary {
  const GuideSummary(this.id, this.version, this.sources, this.passages);
  final String id;
  final String version;
  final int sources;
  final int passages;
}

/// Why the app could not use a guide file.
class GuideProblem implements Exception {
  const GuideProblem(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Opens the guide at [path] as the app does; throws [GuideProblem] when
/// the app could not use it. Stricter than the app on purpose in a few
/// places (an empty id, no passages, a region not like JP or JP-28,
/// vectors that do not match the passages): those guides open but do
/// not work well.
GuideSummary checkGuide(String path) {
  if (!File(path).existsSync()) throw GuideProblem('$path: no such file');
  final Database db;
  try {
    db = sqlite3.open(path, mode: OpenMode.readOnly);
  } on SqliteException catch (e) {
    throw GuideProblem('not a guide file: ${e.message}');
  }
  try {
    final meta = <String, String>{};
    for (final r in db.select('SELECT key, value FROM meta')) {
      if (r['key'] is! String || r['value'] is! String) {
        throw const GuideProblem('meta: a key or value is not text');
      }
      meta[r['key'] as String] = r['value'] as String;
    }
    final id = meta['id'] ?? '';
    final version = meta['version'] ?? '';
    if (id.isEmpty) throw const GuideProblem('meta: no id');
    if (version.isEmpty) throw const GuideProblem('meta: no version');
    for (final (k, shape) in [
      ('name', nameShape),
      ('notice', noticeShape),
      ('suggestions', suggestionsShape),
      ('synonyms', synonymsShape),
    ]) {
      final Object? v;
      try {
        v = jsonDecode(meta[k] ?? '{}');
      } on FormatException {
        throw GuideProblem('meta $k: broken JSON');
      }
      if (shape(v) case final want?) throw GuideProblem('meta $k: not $want');
    }
    final sources = <String>{};
    // All columns: the app reads the optional ones (region) when there.
    for (final r in db.select('SELECT * FROM sources')) {
      for (final k in [
        'id',
        'title',
        'publisher',
        'url',
        'licence',
        'attribution',
      ]) {
        if (r[k] is! String) throw GuideProblem('source ${r['id']}: no $k');
      }
      if (r.containsKey('region') && r['region'] != null) {
        final region = r['region'];
        // Compared as it is: 'jp' would make the source foreign.
        if (region is! String || !regionCode.hasMatch(region)) {
          throw GuideProblem(
            'source ${r['id']}: region is not like JP or JP-28',
          );
        }
      }
      sources.add(r['id'] as String);
    }
    var count = 0;
    for (final r in db.select('SELECT * FROM passages ORDER BY id')) {
      if (r['id'] is! int) {
        throw GuideProblem('passage ${r['id']}: id is not a number');
      }
      for (final k in ['original', 'original_heading']) {
        if (r.containsKey(k) && r[k] != null && r[k] is! String) {
          throw GuideProblem('passage ${r['id']}: $k is not text');
        }
      }
      if (!sources.contains(r['source_id'])) {
        throw GuideProblem('passage ${r['id']}: its source is missing');
      }
      if (r['text'] is! String) {
        throw GuideProblem('passage ${r['id']}: no text');
      }
      if (r['heading'] != null && r['heading'] is! String) {
        throw GuideProblem('passage ${r['id']}: heading is not text');
      }
      count++;
    }
    if (count == 0) throw const GuideProblem('no passages');
    bool has(String table) => db.select(
      'SELECT 1 FROM sqlite_master WHERE name = ?',
      [table],
    ).isNotEmpty;
    // Optional tables, read whole by the app when they are there.
    if (has('passage_texts')) {
      for (final r in db.select('SELECT * FROM passage_texts')) {
        if (r['passage_id'] is! int ||
            r['lang'] is! String ||
            r['text'] is! String ||
            (r['heading'] != null && r['heading'] is! String)) {
          throw const GuideProblem('passage_texts: a row is incomplete');
        }
      }
    }
    if (has('vectors')) {
      final perModel = <String, int>{};
      // The app's own query (needs passage_id).
      for (final r in db.select(
        'SELECT model, vec FROM vectors ORDER BY model, passage_id',
      )) {
        final vec = r['vec'];
        if (r['model'] is! String ||
            vec is! Uint8List ||
            vec.isEmpty ||
            vec.lengthInBytes % 4 != 0) {
          throw const GuideProblem('vectors: a row is incomplete');
        }
        perModel[r['model'] as String] =
            (perModel[r['model'] as String] ?? 0) + 1;
      }
      // One vector per passage, or the app's search lines them up wrong
      // (it then works out its own, slowly, on the phone).
      for (final e in perModel.entries) {
        if (e.value != count) {
          throw GuideProblem(
            'vectors: ${e.value} for ${e.key}, but $count passages',
          );
        }
      }
    }
    for (final r in [
      ...db.select('SELECT * FROM alerts'),
      // Safety lines the app shows only with a rule of its own.
      if (has('guarded_alerts')) ...db.select('SELECT * FROM guarded_alerts'),
    ]) {
      if (!sources.contains(r['source_id'])) {
        throw GuideProblem('alert ${r['id']}: its source is missing');
      }
      if (r['id'] is! String || r['text'] is! String) {
        throw GuideProblem('alert ${r['id']}: no id or text');
      }
      if (r['text_en'] != null && r['text_en'] is! String) {
        throw GuideProblem('alert ${r['id']}: text_en is not text');
      }
      for (final k in ['match_all', 'match_all_en']) {
        if (!r.containsKey(k)) continue;
        final Object? v;
        try {
          v = jsonDecode(r[k] as String? ?? '[]');
        } on Object {
          throw GuideProblem('alert ${r['id']}: broken $k');
        }
        if (groupsShape(v) != null) {
          throw GuideProblem('alert ${r['id']}: $k is not ${groupsShape(v)}');
        }
      }
    }
    return GuideSummary(id, version, sources.length, count);
  } on GuideProblem {
    rethrow;
  } on SqliteException catch (e) {
    throw GuideProblem(e.message);
  } on Object catch (e) {
    // A row of a shape not foreseen above: still a reason, never a crash.
    throw GuideProblem('$e');
  } finally {
    db.close();
  }
}
