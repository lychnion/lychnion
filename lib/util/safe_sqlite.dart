import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

/// Opening SQLite files that came from a package: guides, sites and
/// inundation tiles (lychnion/lychnion#115).
///
/// A package is signed by a publisher the user added, which is a label,
/// not a grant of trust: one hostile or compromised publisher can ship a
/// crafted file. So such files are opened read-only with the features a
/// crafted schema could use turned off, checked with `quick_check`, and
/// every table the app reads must be an ordinary table with the expected
/// columns. Readers then check counts and lengths with [SafeRow] before
/// they keep anything.

// sqlite3_db_config options (https://www.sqlite.org/c3ref/c_dbconfig_defensive.html).
const _enableTrigger = 1003;
const _enableLoadExtension = 1005;
const _defensive = 1010;
const _enableView = 1015;
const _trustedSchema = 1017;

/// Opens the SQLite file at [path] for reading package data, or throws a
/// [FormatException] if it is larger than [maxBytes], fails SQLite's
/// `quick_check`, or lacks one of [tables] (name → columns that must be
/// there) as an ordinary table. Tables named in [optionalTables] may be
/// missing, but when present must be ordinary tables with those columns.
///
/// [quickCheck] off: for a large file read a tile at a time, where
/// quick_check would read every page on opening, and a damaged page only
/// fails the read that meets it.
///
/// The caller closes the database.
Database openPackageSqlite(
  String path, {
  required int maxBytes,
  required Map<String, Set<String>> tables,
  Map<String, Set<String>> optionalTables = const {},
  bool quickCheck = true,
}) {
  final size = File(path).lengthSync();
  if (size > maxBytes) {
    throw FormatException('$path: $size bytes, more than $maxBytes');
  }
  _checkNoSidecars(path);
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    for (final (key, value) in const [
      (_enableLoadExtension, 0),
      (_defensive, 1),
      (_trustedSchema, 0),
      (_enableTrigger, 0),
      (_enableView, 0),
    ]) {
      db.config.setIntConfig(key, value);
    }
    db.execute('PRAGMA query_only = ON');
    db.execute('PRAGMA cell_size_check = ON');
    db.execute('PRAGMA mmap_size = 0');
    // quick_check would evaluate the file's CHECK expressions, in any
    // table: one can allocate hundreds of megabytes (zeroblob).
    db.execute('PRAGMA ignore_check_constraints = ON');
    // Before quick_check, which would compute generated columns too.
    _checkNoGeneratedColumns(db, path);
    if (quickCheck) {
      final check = db.select('PRAGMA quick_check(1)');
      if (check.length != 1 || check.first.values.first != 'ok') {
        throw FormatException('$path: SQLite quick_check failed');
      }
    }
    for (final MapEntry(key: name, value: columns) in tables.entries) {
      _checkTable(db, path, name, columns, required: true);
    }
    for (final MapEntry(key: name, value: columns) in optionalTables.entries) {
      _checkTable(db, path, name, columns, required: false);
    }
    return db;
  } on SqliteException catch (e) {
    db.close();
    throw FormatException('$path: ${e.message}');
  } catch (_) {
    db.close();
    rethrow;
  }
}

/// Whether [name] is in the file as an ordinary table (whatever its
/// columns). Call only on a database from [openPackageSqlite].
bool hasTable(Database db, String name) => db.select(
  "SELECT 1 FROM sqlite_schema WHERE type = 'table' AND name = ?",
  [name],
).isNotEmpty;

/// Whether the table [name] has row ids: not when it was made
/// `WITHOUT ROWID`, where `ORDER BY rowid` is an error.
bool hasRowid(Database db, String name) => db.select(
  "SELECT 1 FROM pragma_table_list(?) WHERE schema = 'main' AND wr = 0",
  [name],
).isNotEmpty;

/// A package file is opened alone: a write-ahead log or rollback journal
/// next to it would be read with it (a WAL can hold a database far larger
/// than the file's limit), and a file in WAL mode needs one.
void _checkNoSidecars(String path) {
  for (final suffix in const ['-wal', '-shm', '-journal']) {
    if (File('$path$suffix').existsSync()) {
      throw FormatException('$path: a $suffix file is next to it');
    }
  }
  final header = Uint8List(20);
  final f = File(path).openSync();
  try {
    if (f.readIntoSync(header) == 20 &&
        String.fromCharCodes(header, 0, 15) == 'SQLite format 3' &&
        (header[18] != 1 || header[19] != 1)) {
      // Bytes 18 and 19: 1 rollback journal, 2 WAL.
      throw FormatException('$path: not in rollback-journal mode');
    }
  } finally {
    f.closeSync();
  }
}

/// No ordinary table may have a generated column: its expression would
/// run on every read and in quick_check, also in a table the app never
/// reads.
void _checkNoGeneratedColumns(Database db, String path) {
  for (final t in db.select(
    "SELECT name, sql FROM sqlite_schema WHERE type = 'table'",
  )) {
    final sql = (t['sql'] as String? ?? '').trimLeft().toUpperCase();
    if (sql.startsWith('CREATE VIRTUAL')) continue;
    for (final c in db.select('SELECT hidden FROM pragma_table_xinfo(?)', [
      t['name'],
    ])) {
      if (c['hidden'] != 0) {
        throw FormatException('$path: ${t['name']} has a generated column');
      }
    }
  }
}

/// A column default the app accepts: NULL, a number, or text of at most
/// 64 characters. A default fills every row that does not store the
/// column, so a long one (or an expression such as zeroblob) makes a
/// small file expand to gigabytes when read.
final _shortDefault = RegExp(
  r"^(NULL|[-+]?[0-9]{1,20}(\.[0-9]{1,20})?|'[^']{0,64}')$",
);

void _checkTable(
  Database db,
  String path,
  String name,
  Set<String> columns, {
  required bool required,
}) {
  final rows = db.select('SELECT type, sql FROM sqlite_schema WHERE name = ?', [
    name,
  ]);
  if (rows.isEmpty) {
    if (required) throw FormatException('$path: no table $name');
    return;
  }
  final sql = (rows.first['sql'] as String? ?? '').trimLeft().toUpperCase();
  // A view or a virtual table runs code the schema chooses on every read.
  if (rows.first['type'] != 'table' || sql.startsWith('CREATE VIRTUAL')) {
    throw FormatException('$path: $name is not an ordinary table');
  }
  final have = <String>{};
  // table_xinfo also lists generated columns (hidden 2 or 3): those
  // compute their value with an expression from the file.
  for (final c in db.select(
    'SELECT name, hidden, dflt_value FROM pragma_table_xinfo(?)',
    [name],
  )) {
    if (c['hidden'] != 0) {
      throw FormatException('$path: $name has a generated column');
    }
    final d = c['dflt_value'] as String?;
    if (d != null && !_shortDefault.hasMatch(d.trim())) {
      throw FormatException('$path: $name.${c['name']} has a long default');
    }
    have.add(c['name'] as String);
  }
  final missing = columns.difference(have);
  if (missing.isNotEmpty) {
    throw FormatException('$path: $name lacks ${missing.join(', ')}');
  }
}

/// `SELECT` of the [wanted] columns of [table] that the file has, in that
/// order: never `SELECT *`, which would also read columns the app does
/// not check (a huge blob in an unused column).
String selectColumns(Database db, String table, List<String> wanted) {
  // [table] and [wanted] are constant names from the app, never from the file.
  assert(wanted.isNotEmpty && !wanted.any((c) => c.contains('"')));
  // SQLite column names are not case-sensitive.
  final have = {
    for (final c in db.select('SELECT name FROM pragma_table_xinfo(?)', [
      table,
    ]))
      (c['name'] as String).toLowerCase(),
  };
  final cols = [
    for (final c in wanted)
      if (have.contains(c.toLowerCase())) '"$c"',
  ];
  return 'SELECT ${cols.join(', ')} FROM "$table"';
}

/// Throws a [FormatException] if [table] has more than [max] rows: a
/// crafted file could otherwise make the app build millions of objects.
void checkRowCount(Database db, String table, int max) {
  // [table] is always a constant name from the app, never from the file.
  final n = db.select('SELECT count(*) AS n FROM "$table"').first['n'] as int;
  if (n > max) {
    throw FormatException('$table: $n rows, more than $max');
  }
}

/// Typed reads of package rows: a wrong type, a missing value or a value
/// longer than allowed is a [FormatException], never a cast error.
extension SafeRow on Row {
  String text(String column, {required int max}) {
    final v = this[column];
    if (v is! String) throw FormatException('$column: not text');
    if (v.length > max) {
      throw FormatException('$column: ${v.length} characters, more than $max');
    }
    return v;
  }

  /// Null when the value is null or the column is not in the row (an
  /// older file without it).
  String? textOrNull(String column, {required int max}) =>
      !containsKey(column) || this[column] == null
      ? null
      : text(column, max: max);

  /// A whole number in [min] .. [max].
  int integer(String column, {required int min, required int max}) {
    final v = this[column];
    if (v is! int || v < min || v > max) {
      throw FormatException('$column: not a whole number in $min..$max');
    }
    return v;
  }

  /// A finite number in [min] .. [max].
  double real(String column, {required double min, required double max}) {
    final v = this[column];
    if (v is! num || !v.isFinite || v < min || v > max) {
      throw FormatException('$column: not a number in $min..$max');
    }
    return v.toDouble();
  }

  Uint8List blob(String column, {required int max}) {
    final v = this[column];
    if (v is! Uint8List) throw FormatException('$column: not a blob');
    if (v.length > max) {
      throw FormatException('$column: ${v.length} bytes, more than $max');
    }
    return v;
  }
}
