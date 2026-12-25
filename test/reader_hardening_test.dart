// Crafted and truncated files for the guide and map readers
// (lychnion/lychnion#115): any publisher the user added can ship one. Each
// must be refused with a FormatException (never a cast error, a range
// error or a huge allocation), and the readers must keep working on the
// real files.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart' show MemoryImage;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/open_guide.dart';
import 'package:lychnion/map/evac_sites.dart';
import 'package:lychnion/map/inundation_tiles.dart';
import 'package:lychnion/map/route_graph.dart';
import 'package:lychnion/util/safe_sqlite.dart';
import 'package:sqlite3/sqlite3.dart';

import 'route_graph_test.dart' show encode;

const corePath = 'assets/packages/jp.bousai.core.sqlite';
const sitesPath = 'assets/maps/jp.map.nishinomiya.sites.sqlite';

final throwsFormat = throwsA(isA<FormatException>());

late Directory tmp;
var _n = 0;

/// A new file path in the test's temporary folder.
String newPath([String ext = 'sqlite']) => '${tmp.path}/f${_n++}.$ext';

/// A copy of the real file at [from], changed with [sql].
String copyWith(String from, List<String> sql) {
  final path = newPath();
  File(from).copySync(path);
  final db = sqlite3.open(path);
  sql.forEach(db.execute);
  db.close();
  return path;
}

/// A small guide made from scratch: one source, [passages] passages.
String smallGuide({
  int passages = 1,
  String passagesTable =
      'CREATE TABLE passages(id INTEGER PRIMARY KEY, source_id TEXT, '
      'heading TEXT, text TEXT)',
  List<String> extra = const [],
}) {
  final path = newPath();
  final db = sqlite3.open(path)
    ..execute('CREATE TABLE meta(key TEXT, value TEXT)')
    ..execute(
      'CREATE TABLE sources(id TEXT, title TEXT, publisher TEXT, url TEXT, '
      'licence TEXT, attribution TEXT)',
    )
    ..execute(passagesTable)
    ..execute(
      'CREATE TABLE alerts(id TEXT, source_id TEXT, text TEXT, '
      'match_all TEXT)',
    )
    ..execute("INSERT INTO meta VALUES ('id', 'x.test'), ('title', 'T')")
    ..execute("INSERT INTO sources VALUES ('s', 't', 'p', 'u', 'l', 'a')");
  if (passages > 0 &&
      !passagesTable.contains('VIEW') &&
      !passagesTable.contains('VIRTUAL')) {
    final ins = db.prepare(
      "INSERT INTO passages(id, source_id, heading, text) "
      "VALUES (?, 's', 'h', 't')",
    );
    db.execute('BEGIN');
    for (var i = 1; i <= passages; i++) {
      ins.execute([i]);
    }
    db.execute('COMMIT');
    ins.close();
  }
  extra.forEach(db.execute);
  db.close();
  return path;
}

void main() {
  setUpAll(() => tmp = Directory.systemTemp.createTempSync('fk_115'));
  tearDownAll(() => tmp.deleteSync(recursive: true));

  group('safe SQLite open', () {
    test('a small guide made here opens', () {
      expect(KnowledgePackage.open(smallGuide()).passages, hasLength(1));
    });

    test('safety lines keep their stored order, whatever the index', () {
      // SQLite reads this index instead of the table (it holds every column
      // the app asks for), so without ORDER BY the lines come out by id.
      final path = smallGuide(
        extra: [
          'ALTER TABLE alerts ADD COLUMN unused_1 TEXT',
          'ALTER TABLE alerts ADD COLUMN unused_2 TEXT',
          'CREATE INDEX by_id ON alerts(id, source_id, text, match_all)',
          for (final id in ['c', 'a', 'b'])
            "INSERT INTO alerts(id, source_id, text, match_all) "
                "VALUES ('$id', 's', 't', '[]')",
        ],
      );
      expect(
        [for (final a in KnowledgePackage.open(path).alerts) a.id],
        ['c', 'a', 'b'],
      );
    });

    test('a guide whose safety lines are WITHOUT ROWID still opens', () {
      final path = smallGuide(
        extra: [
          'DROP TABLE alerts',
          'CREATE TABLE alerts(id TEXT PRIMARY KEY, source_id TEXT, '
              'text TEXT, match_all TEXT) WITHOUT ROWID',
          "INSERT INTO alerts VALUES ('a', 's', 't', '[]')",
        ],
      );
      expect(KnowledgePackage.open(path).alerts.single.id, 'a');
    });

    group('safety lines in guarded_alerts', () {
      const table =
          'CREATE TABLE guarded_alerts(id TEXT, source_id TEXT, text TEXT, '
          'match_all TEXT, text_en TEXT, match_all_en TEXT)';
      const wrapUp =
          "INSERT INTO guarded_alerts VALUES ('hypothermia-wrap-up', 's', "
          "'くるまる', '[[\"寒い\"]]', 'Wrap up', '[[\"cold\"]]')";
      List<Alert> read(List<String> sql) =>
          KnowledgePackage.open(smallGuide(extra: sql)).alerts;

      test('come after all others, with their words and texts', () {
        final lines = read([
          table,
          wrapUp,
          "INSERT INTO alerts VALUES ('b', 's', 't', '[]'), "
              "('a', 's', 't', '[]')",
        ]);
        expect(
          [for (final l in lines) l.id],
          ['b', 'a', 'hypothermia-wrap-up'],
        );
        expect(lines.last.textIn('en'), 'Wrap up');
        expect(lines.last.matches('寒い'), isTrue);
        expect(lines.last.matches('He is COLD'), isTrue);
      });

      test('without a rule in this app are left out', () {
        final lines = read([
          table,
          "INSERT INTO guarded_alerts VALUES "
              "('from-a-later-version', 's', 't', '[[\"寒い\"]]', NULL, NULL)",
          wrapUp,
        ]);
        expect([for (final l in lines) l.id], ['hypothermia-wrap-up']);
      });

      test('need a signer that may sign safety lines', () {
        // As Ask opens every guide.
        final path = smallGuide(extra: [table, wrapUp]);
        for (final may in [true, false]) {
          final log = <Map<String, Object?>>[];
          final p = openGuide(
            'x.test',
            path,
            safetyLines: may,
            signer: 'someone',
            noLinesReason: 'why',
            log: log.add,
          )!;
          expect(p.passages, isNotEmpty);
          expect(p.alerts, hasLength(may ? 1 : 0));
          expect(log, may ? isEmpty : hasLength(1));
          if (!may) expect(log.single['reason'], 'why');
        }
        final log = <Map<String, Object?>>[];
        expect(
          openGuide(
            'x.test',
            '$path.none',
            safetyLines: true,
            signer: 'someone',
            log: log.add,
          ),
          isNull,
        );
        expect(log.single['event'], 'package_skipped');
      });

      test('come after the lines of all guides', () {
        final merged = KnowledgePackage.merge([
          for (final sql in [
            [table, wrapUp, "INSERT INTO alerts VALUES ('a', 's', 't', '[]')"],
            ["INSERT INTO alerts VALUES ('b', 's', 't', '[]')"],
          ])
            KnowledgePackage.open(smallGuide(extra: sql)),
        ]);
        expect(
          [for (final l in merged.alerts) l.id],
          ['a', 'b', 'hypothermia-wrap-up'],
        );
      });

      test('are read from a table WITHOUT ROWID', () {
        final lines = read([
          'CREATE TABLE guarded_alerts(id TEXT PRIMARY KEY, source_id TEXT, '
              'text TEXT, match_all TEXT) WITHOUT ROWID',
          "INSERT INTO guarded_alerts VALUES "
              "('hypothermia-wrap-up', 's', 't', '[]')",
        ]);
        expect(lines, hasLength(1));
      });

      test('have the same limits and checks', () {
        String rows(String into, int n) =>
            'WITH RECURSIVE c(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM c '
            'WHERE i < $n) INSERT INTO $into(id, source_id, text, match_all) '
            "SELECT 'x' || i, 's', 't', '[]' FROM c";
        // Both tables count together.
        const max = PackageLimits.alerts;
        expect(read([table, rows('alerts', max - 1), wrapUp]), hasLength(max));
        final long = 'x' * (PackageLimits.alertText + 1);
        for (final sql in [
          [table, rows('alerts', max), wrapUp],
          [table, rows('guarded_alerts', max + 1)],
          [
            table,
            "INSERT INTO guarded_alerts VALUES ('i', 'none', 't', '[]', "
                'NULL, NULL)',
          ],
          [
            table,
            "INSERT INTO guarded_alerts VALUES ('i', 's', '$long', '[]', "
                'NULL, NULL)',
          ],
          [
            table,
            "INSERT INTO guarded_alerts VALUES ('i', 's', 't', '{\"a\": 1}', "
                'NULL, NULL)',
          ],
          ['CREATE VIEW guarded_alerts AS SELECT * FROM alerts'],
          ['CREATE TABLE guarded_alerts(id TEXT, text TEXT)'],
        ]) {
          expect(
            () => read(sql),
            throwsFormat,
            reason: sql.last.substring(0, 40),
          );
        }
      });
    });

    test('no extension loading, no writes', () {
      final db = openPackageSqlite(
        smallGuide(),
        maxBytes: 1 << 20,
        tables: const {},
      );
      addTearDown(db.close);
      expect(
        () => db.select("SELECT load_extension('/tmp/nothing')"),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => db.execute("INSERT INTO meta VALUES ('a', 'b')"),
        throwsA(isA<SqliteException>()),
      );
    });

    test('a file larger than the limit is not opened', () {
      final path = newPath();
      // Sparse: takes no disk space.
      File(path).openSync(mode: FileMode.write)
        ..truncateSync(PackageLimits.fileBytes + 1)
        ..closeSync();
      expect(() => KnowledgePackage.open(path), throwsFormat);
    });

    test('a file that is not SQLite', () {
      final path = newPath();
      File(path).writeAsStringSync('not a database ' * 100);
      expect(() => KnowledgePackage.open(path), throwsFormat);
      expect(() => KnowledgePackage.readInfo(path), throwsFormat);
      expect(() => EvacSites.open(path), throwsFormat);
      expect(() => InundationTiles.open(path), throwsFormat);
    });

    test('a WAL or journal file next to it, or WAL mode, is refused', () {
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final path = smallGuide();
        File('$path$suffix').writeAsBytesSync([0]);
        expect(() => KnowledgePackage.open(path), throwsFormat, reason: suffix);
      }
      final wal = smallGuide();
      sqlite3.open(wal)
        ..execute('PRAGMA journal_mode = WAL')
        ..close();
      expect(File('$wal-wal').existsSync(), isFalse, reason: 'checkpointed');
      expect(() => KnowledgePackage.open(wal), throwsFormat);
    });

    test('CHECK constraints are not evaluated, in any table', () {
      // A row that breaks its CHECK: quick_check would report it, and an
      // expression there could allocate without limit.
      final path = smallGuide(
        extra: [
          'CREATE TABLE other(a INTEGER CHECK (a > 5))',
          'PRAGMA ignore_check_constraints = ON',
          'INSERT INTO other VALUES (1)',
        ],
      );
      expect(KnowledgePackage.open(path).passages, hasLength(1));
    });

    test('a generated column in any table is refused', () {
      final path = smallGuide(
        extra: [
          "CREATE TABLE other(a TEXT, b TEXT GENERATED ALWAYS AS (a || 'x'))",
        ],
      );
      expect(() => KnowledgePackage.open(path), throwsFormat);
    });

    test('long or computed column defaults are refused', () {
      for (final d in [
        "'${'x' * 65}'",
        '(zeroblob(1000000))',
        "x'00'",
        "(hex(randomblob(10)))",
      ]) {
        final path = smallGuide(
          passagesTable:
              'CREATE TABLE passages(id INTEGER PRIMARY KEY, source_id TEXT, '
              'heading TEXT, text TEXT, original TEXT DEFAULT $d)',
        );
        expect(() => KnowledgePackage.open(path), throwsFormat, reason: d);
      }
      // Short ones, as the real builder writes ('JP', 0), are fine.
      final ok = smallGuide(
        extra: [
          "ALTER TABLE sources ADD COLUMN region TEXT NOT NULL DEFAULT 'JP'",
          'ALTER TABLE passages ADD COLUMN n INTEGER DEFAULT 0',
        ],
      );
      expect(KnowledgePackage.open(ok).sources['s']!.region, 'JP');
    });

    test('a truncated guide', () {
      final bytes = File(corePath).readAsBytesSync();
      for (final cut in [100, 4096, bytes.length ~/ 2, bytes.length - 1]) {
        final path = newPath();
        File(path).writeAsBytesSync(bytes.sublist(0, cut));
        expect(
          () => KnowledgePackage.open(path),
          throwsFormat,
          reason: 'cut at $cut',
        );
      }
    });
  });

  group('guide schema', () {
    test('passages as a view are refused', () {
      final path = smallGuide(
        passagesTable:
            'CREATE VIEW passages AS SELECT 1 AS id, '
            "'s' AS source_id, 'h' AS heading, 't' AS text",
      );
      expect(() => KnowledgePackage.open(path), throwsFormat);
    });

    test('passages as a virtual table are refused', () {
      final path = smallGuide(
        passagesTable:
            'CREATE VIRTUAL TABLE passages USING '
            'fts5(id, source_id, heading, text)',
      );
      expect(() => KnowledgePackage.open(path), throwsFormat);
    });

    test('a generated column is refused', () {
      final path = smallGuide(
        passagesTable:
            'CREATE TABLE passages(id INTEGER PRIMARY KEY, source_id TEXT, '
            "heading TEXT, text TEXT GENERATED ALWAYS AS ('x') VIRTUAL)",
      );
      expect(() => KnowledgePackage.open(path), throwsFormat);
    });

    test('a missing table or column is refused', () {
      expect(
        () => KnowledgePackage.open(smallGuide(extra: ['DROP TABLE alerts'])),
        throwsFormat,
      );
      final path = smallGuide(
        passages: 0,
        passagesTable:
            'CREATE TABLE passages(id INTEGER PRIMARY KEY, source_id TEXT, '
            'text TEXT)',
      );
      expect(() => KnowledgePackage.open(path), throwsFormat);
    });
  });

  group('guide values', () {
    test('too many passages', () {
      final path = smallGuide(passages: PackageLimits.passages + 1);
      expect(() => KnowledgePackage.open(path), throwsFormat);
    });

    test('a passage too long, or of the wrong type', () {
      final long = 'あ' * (PackageLimits.passageText + 1);
      expect(
        () => KnowledgePackage.open(
          smallGuide(extra: ["UPDATE passages SET text = '$long'"]),
        ),
        throwsFormat,
      );
      expect(
        () => KnowledgePackage.open(
          smallGuide(extra: ["UPDATE passages SET text = x'00'"]),
        ),
        throwsFormat,
      );
      expect(
        () => KnowledgePackage.open(
          smallGuide(extra: ["UPDATE passages SET heading = x'01'"]),
        ),
        throwsFormat,
      );
    });

    test('a passage without its source', () {
      final path = smallGuide(
        extra: ["UPDATE passages SET source_id = 'gone'"],
      );
      expect(() => KnowledgePackage.open(path), throwsFormat);
    });

    test('JSON of the wrong shape in meta and alerts', () {
      for (final sql in [
        "INSERT INTO meta VALUES ('synonyms', '[1, 2]')",
        "INSERT INTO meta VALUES ('synonyms', '{\"a\": [1]}')",
        "INSERT INTO meta VALUES ('notice', '{\"ja\": \"not a list\"}')",
        "INSERT INTO meta VALUES ('name', '{\"ja\": 3}')",
        "INSERT INTO meta VALUES ('suggestions', '{\"ja\": [{}]}')",
        "INSERT INTO meta VALUES ('synonyms', '{broken')",
        "INSERT INTO alerts VALUES ('a', 's', 't', '{\"not\": \"a list\"}')",
      ]) {
        expect(
          () => KnowledgePackage.open(smallGuide(extra: [sql])),
          throwsFormat,
          reason: sql,
        );
      }
      expect(
        () => KnowledgePackage.readInfo(
          smallGuide(extra: ["INSERT INTO meta VALUES ('name', '[]')"]),
        ),
        throwsFormat,
      );
    });

    test('meta without an id', () {
      final path = smallGuide(extra: ["DELETE FROM meta WHERE key = 'id'"]);
      expect(() => KnowledgePackage.open(path), throwsFormat);
      expect(() => KnowledgePackage.readInfo(path), throwsFormat);
    });

    test('vectors: odd lengths, unaligned, mixed, too many, not numbers', () {
      String withVectors(List<Uint8List> vecs, {int passages = 2}) {
        final path = smallGuide(
          passages: passages,
          extra: [
            'CREATE TABLE vectors(model TEXT, passage_id INTEGER, vec BLOB)',
          ],
        );
        final db = sqlite3.open(path);
        for (var i = 0; i < vecs.length; i++) {
          db.execute("INSERT INTO vectors VALUES ('m', ?, ?)", [
            i + 1,
            vecs[i],
          ]);
        }
        db.close();
        return path;
      }

      Uint8List floats(List<double> v) =>
          Float32List.fromList(v).buffer.asUint8List();

      // Fine: two vectors of two numbers.
      final ok = KnowledgePackage.open(
        withVectors([
          floats([1, 0]),
          floats([0, 1]),
        ]),
      );
      expect(ok.vectors['m'], [
        [1, 0],
        [0, 1],
      ]);
      for (final (why, vecs) in [
        ('not whole floats', [Uint8List(6), Uint8List(6)]),
        ('empty', [Uint8List(0), Uint8List(0)]),
        (
          'lengths differ',
          [
            floats([1, 0]),
            floats([1, 0, 0]),
          ],
        ),
        (
          'more than passages',
          [
            floats([1]),
            floats([1]),
            floats([1]),
          ],
        ),
        (
          'not a number',
          [
            floats([double.nan]),
            floats([1]),
          ],
        ),
        ('too long', [Uint8List(PackageLimits.vectorBytes + 4)]),
      ]) {
        expect(
          () => KnowledgePackage.open(withVectors(vecs)),
          throwsFormat,
          reason: why,
        );
      }
    });

    test('vectors: too many models, or too many values in all', () {
      String guide(int passages, int models, int dims) {
        final path = smallGuide(
          passages: passages,
          extra: [
            'CREATE TABLE vectors(model TEXT, passage_id INTEGER, vec BLOB)',
          ],
        );
        final db = sqlite3.open(path)..execute('BEGIN');
        final ins = db.prepare('INSERT INTO vectors VALUES (?, ?, ?)');
        final vec = Float32List(dims)..fillRange(0, dims, 0.5);
        for (var m = 0; m < models; m++) {
          for (var i = 1; i <= passages; i++) {
            ins.execute(['m$m', i, vec.buffer.asUint8List()]);
          }
        }
        ins.close();
        db
          ..execute('COMMIT')
          ..close();
        return path;
      }

      expect(KnowledgePackage.open(guide(1, 8, 4)).vectors, hasLength(8));
      expect(() => KnowledgePackage.open(guide(1, 9, 4)), throwsFormat);
      final dims = PackageLimits.vectorBytes ~/ 4;
      final passages = PackageLimits.vectorFloats ~/ dims + 1;
      expect(
        () => KnowledgePackage.open(guide(passages, 1, dims)),
        throwsFormat,
      );
    });

    test('older and unusual guides still open', () {
      // original without original_heading, a null match_all, and a huge
      // blob in a column the app does not read.
      final path = smallGuide(
        extra: [
          'ALTER TABLE passages ADD COLUMN original TEXT',
          "UPDATE passages SET original = 'o'",
          'ALTER TABLE passages ADD COLUMN note BLOB',
          'UPDATE passages SET note = zeroblob(${PackageLimits.passageText * 4})',
          "INSERT INTO alerts VALUES ('a', 's', 't', NULL)",
        ],
      );
      final k = KnowledgePackage.open(path);
      expect(k.passages.single.original, 'o');
      expect(k.passages.single.originalHeading, isNull);
      expect(k.alerts.single.matchAll['ja'], isEmpty);
    });

    test('the real guides still open', () {
      final core = KnowledgePackage.open(corePath);
      expect(core.passages, isNotEmpty);
      expect(core.vectors, isNotEmpty);
      expect(KnowledgePackage.readInfo(corePath).id, 'jp.bousai.core');
    });
  });

  group('sites file', () {
    test('the real file still opens', () {
      final s = EvacSites.open(sitesPath);
      expect(s.sites, isNotEmpty);
      expect(s.covers(s.center), isTrue);
    });

    test('crafted values are refused', () {
      for (final sql in [
        'UPDATE sites SET lat = 91',
        "UPDATE sites SET lat = 'north'",
        'UPDATE sites SET lon = -181',
        "UPDATE sites SET name = x'00'",
        "UPDATE sites SET hazards = x'07'",
        "UPDATE sites SET name = '${'x' * (EvacSites.maxField + 1)}'",
        "DELETE FROM meta WHERE key = 'center'",
        "UPDATE meta SET value = '[1]' WHERE key = 'center'",
        "UPDATE meta SET value = '[95, 135]' WHERE key = 'center'",
        "UPDATE meta SET value = '{' WHERE key = 'center'",
        "UPDATE meta SET value = '[1, 2, 3]' WHERE key = 'bbox'",
        "UPDATE meta SET value = '[136, 35, 135, 34]' WHERE key = 'bbox'",
        'DROP TABLE sites',
        'ALTER TABLE sites RENAME TO old; '
            'CREATE VIEW sites AS SELECT * FROM old',
      ]) {
        expect(
          () => EvacSites.open(copyWith(sitesPath, [sql])),
          throwsFormat,
          reason: sql,
        );
      }
    });

    test('older files without uid or address open', () {
      final s = EvacSites.open(
        copyWith(sitesPath, [
          'ALTER TABLE sites DROP COLUMN uid',
          'ALTER TABLE sites DROP COLUMN address',
        ]),
      );
      expect(s.sites.first.uid, '');
      expect(s.sites.first.address, '');
    });

    test('a truncated file', () {
      final bytes = File(sitesPath).readAsBytesSync();
      final path = newPath();
      File(path).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 3));
      expect(() => EvacSites.open(path), throwsFormat);
    });
  });

  group('inundation tiles', () {
    Uint8List png(int w, int h) {
      final b = BytesBuilder()
        ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        ..add([0, 0, 0, 13])
        ..add('IHDR'.codeUnits);
      final d = ByteData(8)
        ..setUint32(0, w)
        ..setUint32(4, h);
      b
        ..add(d.buffer.asUint8List())
        ..add([8, 6, 0, 0, 0, 0, 0, 0, 0]);
      return b.toBytes();
    }

    test('only small PNG images are drawn', () {
      expect(InundationTiles.isSmallPng(png(256, 256)), isTrue);
      expect(InundationTiles.isSmallPng(png(100000, 100000)), isFalse);
      expect(InundationTiles.isSmallPng(png(256, 0)), isFalse);
      expect(
        InundationTiles.isSmallPng(Uint8List.fromList([1, 2, 3])),
        isFalse,
      );
      final jpeg = png(256, 256)..[1] = 0xD8;
      expect(InundationTiles.isSmallPng(jpeg), isFalse);
      final big = Uint8List(InundationTiles.maxTileBytes + 1)
        ..setAll(0, png(256, 256));
      expect(InundationTiles.isSmallPng(big), isFalse);
    });

    String tilesFile(List<(int, int, int, Uint8List)> rows) {
      final path = newPath('mbtiles');
      final db = sqlite3.open(path)
        ..execute(
          'CREATE TABLE tiles (zoom_level INTEGER, tile_column INTEGER, '
          'tile_row INTEGER, tile_data BLOB)',
        );
      for (final (z, x, y, d) in rows) {
        db.execute('INSERT INTO tiles VALUES (?, ?, ?, ?)', [z, x, y, d]);
      }
      db.close();
      return path;
    }

    Uint8List bytesAt(InundationTiles t, int z, int x, int y) => (t.getImage(
      TileCoordinates(x, y, z),
      TileLayer(),
    ) as MemoryImage).bytes;

    test('a repeated key gives one tile; an oversized one is skipped', () {
      final big = Uint8List(InundationTiles.maxTileBytes + 1)
        ..setAll(0, png(256, 256));
      final t = InundationTiles.open(
        tilesFile([
          (10, 1, 1022, big),
          (10, 1, 1022, png(256, 256)),
          (10, 1, 1022, png(256, 256)),
        ]),
      );
      addTearDown(t.dispose);
      expect(bytesAt(t, 10, 1, 1), png(256, 256));
    });

    test('a damaged file draws nothing instead of crashing', () {
      final rows = [for (var i = 0; i < 400; i++) (12, i, 100, png(256, 256))];
      final path = tilesFile(rows);
      final bytes = File(path).readAsBytesSync();
      // Garbage over every page but the first (the schema).
      final rnd = Random(7);
      for (var i = 4096; i < bytes.length; i++) {
        bytes[i] = rnd.nextInt(256);
      }
      File(path).writeAsBytesSync(bytes);
      final InundationTiles t;
      try {
        t = InundationTiles.open(path);
      } on FormatException {
        return; // refused on opening: fine too
      }
      addTearDown(t.dispose);
      for (var i = 0; i < 400; i += 37) {
        expect(() => bytesAt(t, 12, i, (1 << 12) - 1 - 100), returnsNormally);
      }
    });

    test('tiles as a view are refused', () {
      final path = newPath('mbtiles');
      sqlite3.open(path)
        ..execute(
          'CREATE VIEW tiles AS SELECT 1 AS zoom_level, 1 AS tile_column, '
          '1 AS tile_row, x\'00\' AS tile_data',
        )
        ..close();
      expect(() => InundationTiles.open(path), throwsFormat);
    });
  });

  group('routes.bin', () {
    // Two crossing streets: five nodes, sorted by cell.
    final nodes = [
      for (var i = 0; i < 5; i++) LatLng(34.7 + i * 0.0003, 135.3),
    ];
    final edges = [(0, 1), (1, 2), (2, 3), (3, 4)];
    Uint8List v4() => encode(
      nodes,
      edges,
      heights: [5, 6, 7, 8, 9],
      flood: [0, 1, 16 + 0x10 + 0, 0x32, 0x98],
      floodVersion: 4,
    );
    Uint8List v2() => encode(nodes, edges, heights: [5, 6, 7, 8, 9]);

    test('valid version 2 and 4 files parse', () {
      expect(RouteGraph.parse(v2()).hasFlood, isFalse);
      final g = RouteGraph.parse(v4());
      expect(g.depthOf(4), (lo: 8, hi: 9));
      expect(g.walkFrom(nodes[0]).metersTo(nodes[4]), isNotNull);
    });

    test('every truncation is refused', () {
      for (final full in [v2(), v4()]) {
        // The last bytes of a v2 file are padding after the heights.
        for (var cut = 0; cut < full.length - 3; cut++) {
          expect(
            () => RouteGraph.parse(Uint8List.sublistView(full, 0, cut)),
            throwsFormat,
            reason: 'cut at $cut of ${full.length}',
          );
        }
      }
    });

    ByteData header(Uint8List b) => ByteData.sublistView(b);

    test('huge counts in a small file allocate nothing', () {
      final b = v4();
      header(b).setUint32(8, 0xffffffff, Endian.little);
      expect(() => RouteGraph.parse(b), throwsFormat);
      final c = v4();
      header(c).setUint32(12, 0xffffffff, Endian.little);
      expect(() => RouteGraph.parse(c), throwsFormat);
    });

    // Byte positions in the v4 test file: header 16, lat 20, lon 20,
    // offsets 24, targets 32, lengths 16, height 10 (+2 padding), flood 5.
    const offsetsAt = 16 + 20 + 20, targetsAt = offsetsAt + 24;
    const floodAt = targetsAt + 32 + 16 + 12;

    test('offsets that go down or start late are refused', () {
      final down = v4();
      header(down).setUint32(offsetsAt + 4 * 2, 7, Endian.little);
      expect(() => RouteGraph.parse(down), throwsFormat);
      final late = v4();
      header(late).setUint32(offsetsAt, 1, Endian.little);
      expect(() => RouteGraph.parse(late), throwsFormat);
    });

    test('an edge to a node that does not exist is refused', () {
      final b = v4();
      header(b).setUint32(targetsAt, 5, Endian.little);
      expect(() => RouteGraph.parse(b), throwsFormat);
    });

    test('a node off the earth is refused', () {
      final b = v4();
      header(b).setInt32(16, 91000000, Endian.little);
      expect(() => RouteGraph.parse(b), throwsFormat);
    });

    test('inundation values past the depth table are refused', () {
      expect(RouteGraph.parse(v4()).nodeCount, 5);
      expect(v4()[floodAt + 4], 0x98, reason: 'test file layout');
      for (final v in [2, 15, 0xA0, 0x19, 0x22, 0x11, 0xFF]) {
        final b = v4()..[floodAt + 4] = v;
        expect(() => RouteGraph.parse(b), throwsFormat, reason: 'value $v');
      }
      final v3 = encode(
        nodes,
        edges,
        heights: [1, 1, 1, 1, 1],
        flood: [0, 1, 8, 9, 0],
      );
      expect(() => RouteGraph.parse(v3), throwsFormat);
    });

    test('nodes out of cell order are still found', () {
      // 0.0006° apart: cells 0, 0, 1, 1, 2 from south to north, stored
      // as 2, 0, 1, 0, 1.
      final far = [
        for (var i = 0; i < 5; i++) LatLng(34.7 + i * 0.0006, 135.3),
      ];
      final shuffled = [far[4], far[0], far[3], far[1], far[2]];
      final g = RouteGraph.parse(
        encode(
          shuffled,
          [(1, 3), (3, 4), (4, 2), (2, 0)],
          heights: [9, 5, 8, 6, 7],
        ),
      );
      expect(g.nearestNode(far[0])!.node, 1);
      expect(g.nearestNode(far[1])!.node, 3);
      expect(g.walkFrom(far[0]).metersTo(far[4]), isNotNull);
    });

    test('too many nodes in one cell', () {
      final crowd = [
        for (var i = 0; i <= RouteGraph.maxNodesPerCell; i++)
          LatLng(
            34.7001 + (i % 50) * 0.000015,
            135.3001 + (i ~/ 50) * 0.000005,
          ),
      ];
      expect(() => RouteGraph.parse(encode(crowd, const [])), throwsFormat);
      expect(
        RouteGraph.parse(encode(crowd.sublist(1), const [])).nodeCount,
        RouteGraph.maxNodesPerCell,
      );
    });

    test('a crowded cell out of order is found after sorting', () {
      final crowd = [
        for (var i = 0; i <= RouteGraph.maxNodesPerCell; i++)
          LatLng(
            34.7001 + (i % 50) * 0.000015,
            135.3001 + (i ~/ 50) * 0.000005,
          ),
      ];
      // One node of another cell in the middle: the crowd is two runs.
      final split = [
        ...crowd.sublist(0, 10),
        const LatLng(34.71, 135.31),
        ...crowd.sublist(10),
      ];
      expect(() => RouteGraph.parse(encode(split, const [])), throwsFormat);
    });

    test('too many cells', () {
      // One node per cell, in a square of cells.
      const side = 448; // 448² = 200,704 > maxCells
      expect(side * side, greaterThan(RouteGraph.maxCells));
      final spread = [
        for (var y = 0; y < side; y++)
          for (var x = 0; x < side; x++)
            LatLng(34.0005 + y * 0.001, 135.0005 + x * 0.001),
      ];
      expect(() => RouteGraph.parse(encode(spread, const [])), throwsFormat);
    });

    test('a header over the node limit is refused at once', () {
      final b = v4();
      header(b).setUint32(8, RouteGraph.maxNodes + 1, Endian.little);
      expect(() => RouteGraph.parse(b), throwsFormat);
    });

    test('a lookup at a pole looks at every node, not 10^16 cells', () {
      final g = RouteGraph.parse(v2());
      final sw = Stopwatch()..start();
      expect(g.nearestNode(const LatLng(90, 0)), isNull);
      expect(g.nearestNode(const LatLng(-89.999, 10)), isNull);
      expect(g.walkFrom(const LatLng(90, 135)).onNetwork, isFalse);
      expect(sw.elapsedMilliseconds, lessThan(2000));
      // Away from the poles the cells still find nodes.
      expect(g.nearestNode(nodes[2])!.node, 2);
    });

    test('near a pole the full scan finds the same nodes', () {
      // A road crossing 89.99° and one at 60°: around the pole the cells
      // to look at outnumber the nodes, at 60° they do not.
      final polar = [
        for (var i = 0; i < 40; i++) LatLng(89.98 + i * 0.0005, 10 + i * 0.05),
        for (var i = 0; i < 40; i++) LatLng(60 + i * 0.0003, 10),
      ];
      final g = RouteGraph.parse(
        encode(polar, [
          for (var i = 0; i + 1 < 40; i++) (i, i + 1),
          for (var i = 40; i + 1 < 80; i++) (i, i + 1),
        ]),
      );
      Set<int> brute(LatLng p, double m) {
        const r = 6371008.8 * pi / 180;
        return {
          for (var i = 0; i < g.nodeCount; i++)
            if (() {
              final q = g.point(i);
              final dy = (q.latitude - p.latitude) * r;
              final dx =
                  (q.longitude - p.longitude) * r * cos(p.latitude * pi / 180);
              return sqrt(dx * dx + dy * dy) <= m;
            }())
              i,
        };
      }

      for (final p in [
        polar[10],
        const LatLng(89.99, 10.5),
        const LatLng(89.5, 10),
        polar[50],
        const LatLng(60.004, 10),
      ]) {
        for (final m in [60.0, 300.0, 5000.0]) {
          expect(g.nodesNear(p, m).toSet(), brute(p, m), reason: '$p $m m');
        }
      }
      expect(g.nearestNode(polar[10])!.node, 10);
    });

    test('a file larger than the limit is not read', () async {
      final path = newPath('bin');
      File(path).openSync(mode: FileMode.write)
        ..truncateSync(RouteGraph.maxBytes + 1)
        ..closeSync();
      await expectLater(RouteGraph.load(path), throwsFormat);
    });
  });

  // One fuzz run (lychnion/lychnion#115): random bytes changed in real and
  // test files. Every result must be a FormatException or a reader that
  // works; nothing else may escape.
  group('fuzz', () {
    final rnd = Random(115);

    Uint8List mutate(Uint8List src, int changes) {
      final b = Uint8List.fromList(src);
      for (var i = 0; i < changes; i++) {
        b[rnd.nextInt(b.length)] = rnd.nextInt(256);
      }
      return b;
    }

    test('routes.bin', () {
      final src = encode(
        nodes2,
        [for (var i = 0; i + 1 < nodes2.length; i++) (i, i + 1)],
        heights: [for (var i = 0; i < nodes2.length; i++) i.toDouble()],
        flood: [for (var i = 0; i < nodes2.length; i++) i % 2],
        floodVersion: 4,
      );
      var parsed = 0;
      for (var round = 0; round < _rounds * 20; round++) {
        final b = mutate(src, 1 + rnd.nextInt(8));
        final RouteGraph g;
        try {
          g = RouteGraph.parse(b);
        } on FormatException {
          continue;
        }
        parsed++;
        final t = g.walkFrom(nodes2.first, preferHigh: true);
        t.routeTo(nodes2.last);
        expect(() => t.wayOut, returnsNormally);
        for (var i = 0; i < g.nodeCount; i++) {
          g.floodOf(i);
          if (g.depthOf(i) case final d?) depthMetres(d.hi == 9 ? 8 : d.hi);
        }
      }
      expect(parsed, greaterThan(0), reason: 'some changes leave it valid');
      // ignore: avoid_print
      print('fuzz routes.bin: $parsed of ${_rounds * 20} changed files parsed');
    });

    Future<void> fuzzSqlite(
      String from,
      void Function(String path) open,
    ) async {
      final src = File(from).readAsBytesSync();
      var opened = 0;
      for (var round = 0; round < _rounds; round++) {
        final path = newPath();
        // Changes in the first pages hit the schema and the b-tree roots.
        final b = Uint8List.fromList(src);
        for (var i = 0; i < 1 + rnd.nextInt(16); i++) {
          final at = rnd.nextBool()
              ? rnd.nextInt(min(b.length, 16384))
              : rnd.nextInt(b.length);
          b[at] = rnd.nextInt(256);
        }
        File(path).writeAsBytesSync(b);
        try {
          open(path);
          opened++;
        } on FormatException {
          // Refused: fine.
        }
        File(path).deleteSync();
      }
      // ignore: avoid_print
      print('fuzz $from: $opened of $_rounds changed files opened');
    }

    test('guide', () async {
      await fuzzSqlite(corePath, (p) {
        final k = KnowledgePackage.open(p);
        k.parts.first.noticeIn('ja');
      });
      await fuzzSqlite(corePath, KnowledgePackage.readInfo);
    });

    test('sites', () async {
      await fuzzSqlite(sitesPath, (p) {
        final s = EvacSites.open(p);
        s.nearest(s.center);
        s.covers(s.center);
      });
    });
  });
}

/// Changed files per SQLite reader (20 times as many routes.bin files).
/// `flutter test --dart-define=FUZZ_ROUNDS=5000` for a longer run.
const _rounds = int.fromEnvironment('FUZZ_ROUNDS', defaultValue: 150);

/// A street of 40 nodes going north, for the fuzz run.
final nodes2 = [
  for (var i = 0; i < 40; i++) LatLng(34.7 + i * 0.0002, 135.3 + i * 0.0001),
];
