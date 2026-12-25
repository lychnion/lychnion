import 'dart:convert';
import 'dart:io';

import 'package:lychnion_format/lychnion_format.dart';

import 'catalog.dart';
import 'download_store.dart';
import 'downloader.dart';

// A USB stick between places without any network (docs/distribution.md,
// step 5d). The stick holds a normal node folder, so the app, the headless
// node and lychnion-data's export all read and write the same thing:
//
//   lychnion/catalog.json            signed records, files by hash
//   lychnion/blobs/sha256/<sha256>   every file
//
// Nothing on a stick is trusted: records are checked against the
// publishers this device trusts, every file against its hash.

/// The folder on a stick: `<stick>/lychnion`, or the stick itself when its
/// catalog.json is at the top (a node folder copied as it is) or when the
/// picked folder is the `lychnion` folder.
Directory stickFolder(Directory picked) {
  final inner = Directory('${picked.path}/lychnion');
  if (File('${inner.path}/catalog.json').existsSync()) return inner;
  if (File('${picked.path}/catalog.json').existsSync()) return picked;
  if (picked.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ==
      'lychnion') {
    return picked;
  }
  return inner;
}

/// What a copy or a load did.
class StickResult {
  /// Copied to the stick, or installed from it.
  var added = 0;

  /// On the stick already (same or newer), or here already.
  var notNewer = 0;

  /// Records not signed by a publisher this device trusts.
  var notTrusted = 0;

  /// Ids or files that belong to another publisher here.
  var taken = 0;

  /// Items refused for a file the app does not open or one over its cap
  /// (#115), from any publisher: `<id> <version>`.
  final refused = <String>[];

  /// Items not copied: the stick holds another publisher's item of the
  /// same id, trusted here.
  final clashed = <String>[];

  /// Key statements left out of the stick's catalog to keep it under 2 MB
  /// (revocations and theft proofs kept first; #59).
  var keysLeftOut = 0;

  /// Attestations left out of the stick's catalog to keep it under 2 MB (they
  /// go before key statements; withdrawals kept first; #119).
  var attestationsLeftOut = 0;

  /// Publisher statuses left out of the stick's catalog (over 100
  /// publishers, or 2 MB; they go last, Lychnion's kept first; #117).
  var statusLeftOut = 0;

  /// Items whose files were missing, did not match or could not be
  /// written.
  final failed = <String>[];

  /// Loading learned key statements that changed which keys are trusted:
  /// install records and catalogs must be checked again.
  var keysChanged = false;

  /// Key statements from the stick could not be saved: records of a new
  /// key may not be trusted after a restart.
  var keysNotSaved = false;

  /// Attestations from the stick could not be saved (labels only: nothing
  /// else changes).
  var attestationsNotSaved = false;

  /// Publisher statuses from the stick could not be saved (the app may
  /// not say that a newer version exists; nothing else changes).
  var statusNotSaved = false;
}

/// A stick whose catalog.json cannot be read (broken, too large, or from a
/// newer version of the app): nothing is written to it.
class UnreadableStick implements Exception {
  const UnreadableStick(this.reason);
  final String reason;
  @override
  String toString() => 'catalog.json on the stick: $reason';
}

/// Copies everything installed in [store] to [stick]: the stick keeps what
/// it has, an item is replaced only by a newer version (versions only go
/// up), and files no record lists any more are removed from it.
///
/// Records on the stick this device does not trust are kept, unless one of
/// this device's items has the same id: then this device's record takes
/// its place. A stick whose catalog cannot be read is not touched
/// ([UnreadableStick]).
Future<StickResult> copyToStick(DownloadStore store, Directory stick) async {
  final result = StickResult();
  final folder = stickFolder(stick);
  final blobs = Directory('${folder.path}/blobs/sha256');
  // A linked folder would send the writes and the clean-up elsewhere.
  for (final d in [
    if (folder.path != stick.path) folder,
    Directory('${folder.path}/blobs'),
    blobs,
  ]) {
    if (FileSystemEntity.typeSync(d.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const UnreadableStick('a linked folder');
    }
  }
  final old = await _readCatalog(folder);
  await blobs.create(recursive: true);
  // Key statements on the stick stay, and this device adds the ones it
  // knows, so other devices learn of replaced and revoked keys.
  // This device's own first, so statements on the stick cannot crowd
  // them out; of those on the stick, only ones made by keys trusted here.
  final oldStatements = await relevantStatements(store.trust, old?.keys);
  // Duplicates once, revocations first (CatalogDocument.byHash).
  final statements = [...store.publishers.statements, ...oldStatements];
  final trust = store.trust.withStatements(oldStatements);
  // Attestations likewise (labels only, #119): this device's first, then the
  // stick's that a key trusted here for Lychnion signed.
  final attestations = [
    ...store.attestations.attestationsFor(store.trust),
    ...await Attestation.checkAll(old?.attestations, trust),
  ];
  // Statuses likewise (#117): the newest of each publisher is written.
  // A far-future one on the stick (a stolen key's) never displaces the
  // real one.
  final status = PublisherStatus.deciding([
    ...store.status.statusesFor(store.trust),
    ...await PublisherStatus.checkAll(old?.status, trust),
  ], DateTime.now());

  // What the stick has, by id (signatures are kept as they are: the
  // device reading the stick checks them).
  final onStick = <String, PackageRecord>{};
  final trusted = <String>{};
  for (final raw in old?.records ?? const []) {
    final r = _shape(raw);
    if (r == null) continue;
    // An added publisher's model written by an older build is not carried
    // on: every device refuses it anyway (#67).
    if (!mayPublishKind(r.publisher, r.kind)) continue;
    // Nor a record with a file the app does not open or one over its cap
    // (#115): every device refuses it.
    if (recordFileProblem(r) != null) continue;
    final ok = await trust.check(raw) != null;
    final have = onStick[r.id];
    // A trusted record wins over an untrusted one with the same id.
    if (have == null ||
        (ok && !trusted.contains(r.id)) ||
        (ok == trusted.contains(r.id) && isOlder(have.version, r.version))) {
      onStick[r.id] = r;
      if (ok) trusted.add(r.id);
    }
  }

  for (final kind in ItemKind.values) {
    for (final i in store.allInstalled(kind)) {
      final r = i.record;
      final there = onStick[r.id];
      if (there != null &&
          trusted.contains(r.id) &&
          there.publisher != r.publisher) {
        result.clashed.add('${r.id} (${there.publisher})');
        continue;
      }
      final kept =
          there != null &&
          trusted.contains(r.id) &&
          there.publisher == r.publisher &&
          !isOlder(there.version, r.version);
      if (kept && isOlder(r.version, there.version)) {
        // Newer on the stick: kept, but its files must be there.
        result.notNewer++;
        var ok = false;
        try {
          ok = await _onStick(there, blobs);
        } on FileSystemException {
          // Cannot be read: reported below.
        }
        if (!ok) result.failed.add('${there.id} ${there.version}');
        continue;
      }
      // New, newer here, or the same version (its files on the stick are
      // checked, and copied again when missing or damaged).
      var ok = false;
      try {
        ok = await _copyItem(store, i, r, blobs);
      } on FileSystemException {
        // Stick full, a file too large for it, or pulled out: the items
        // copied so far are still listed below.
      }
      if (!ok) {
        result.failed.add('${r.id} ${r.version}');
        continue;
      }
      if (kept) {
        result.notNewer++;
        continue;
      }
      onStick[r.id] = r;
      trusted.add(r.id);
      result.added++;
    }
  }

  final records = onStick.values.toList();
  final String text;
  try {
    final doc = CatalogDocument.byHash(
      records,
      trust: store.trust,
      keys: statements,
      attestations: attestations,
      status: status,
    ).fitted(trust: store.trust);
    result.keysLeftOut = CatalogDocument.keysLeftOut(statements, doc);
    result.attestationsLeftOut = CatalogDocument.attestationsLeftOut(
      attestations,
      doc,
    );
    result.statusLeftOut = CatalogDocument.statusLeftOut(status, doc);
    text = doc.encode();
  } on CatalogTooLarge {
    // Larger, and no device would read the stick any more.
    throw const FileSystemException('catalog.json would be over 2 MB');
  }
  final bytes = utf8.encode(text);
  final tmp = File('${folder.path}/catalog.json.copy');
  _clear(tmp);
  await tmp.writeAsBytes(bytes, flush: true);
  await _replace(tmp, File('${folder.path}/catalog.json'));

  // Files of versions replaced on the stick, and copies left by a stick
  // pulled out earlier.
  final keep = {
    for (final r in records)
      for (final f in r.files) f.sha256,
  };
  // A node folder keeps the files of records whose publisher it was not
  // given (.kept.json); when that cannot be read, nothing is removed.
  final setAside = _keptHashes(folder);
  if (setAside == null) return result;
  keep.addAll(setAside);
  final hash = RegExp(r'^[0-9a-f]{64}(\.copy)?$');
  for (final f in blobs.listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (hash.hasMatch(name) && !keep.contains(name)) f.deleteSync();
  }
  return result;
}

/// Copies the files of [i] to [blobs]; false when a file here is missing.
Future<bool> _copyItem(
  DownloadStore store,
  Installed i,
  PackageRecord r,
  Directory blobs,
) async {
  for (final f in r.files) {
    final target = File('${blobs.path}/${f.sha256}');
    // A file already on the stick is used only when it is right (it may
    // be from a copy that was cut off, or damaged).
    if (_isFile(target) &&
        target.lengthSync() == f.size &&
        await sha256OfFile(target) == f.sha256) {
      continue;
    }
    final source = File(store.path(i, f.name));
    if (!source.existsSync() || source.lengthSync() != f.size) return false;
    final part = File('${target.path}.copy');
    _clear(part);
    try {
      await source.copy(part.path);
      // A file here damaged since it was installed is not passed on.
      if (await sha256OfFile(part) != f.sha256) return false;
      await _replace(part, target);
    } finally {
      if (part.existsSync()) await part.delete();
    }
  }
  return true;
}

/// The file hashes of the records a node set aside in `.kept.json`
/// (empty when there is none); null when it cannot be read.
Set<String>? _keptHashes(Directory folder) {
  final f = File('${folder.path}/.kept.json');
  if (!f.existsSync()) return {};
  try {
    final j = jsonDecode(f.readAsStringSync());
    return {
      for (final r in j as List)
        for (final file in (r as Map)['files'] as List)
          (file as Map)['sha256'] as String,
    };
  } on Object {
    return null;
  }
}

/// Whether every file of [r] is in [blobs] and matches its hash.
Future<bool> _onStick(PackageRecord r, Directory blobs) async {
  for (final f in r.files) {
    final b = File('${blobs.path}/${f.sha256}');
    if (!_isFile(b) ||
        b.lengthSync() != f.size ||
        await sha256OfFile(b) != f.sha256) {
      return false;
    }
  }
  return true;
}

/// Removes whatever is at [f] (a link is removed, not what it points to),
/// so a write there cannot reach another file.
void _clear(File f) {
  switch (FileSystemEntity.typeSync(f.path, followLinks: false)) {
    case FileSystemEntityType.notFound:
      return;
    case FileSystemEntityType.link:
      Link(f.path).deleteSync();
    default:
      f.deleteSync();
  }
}

/// Installs from [stick] what is newer than what [store] has, or the same
/// version when the one here is no longer usable (its key was revoked):
/// records of trusted publishers only, every file checked by its hash,
/// versions never go down, ids and file names stay with their publisher.
/// The files of one item are all checked before any of them replaces an
/// installed one, and the installed files come back if the install fails
/// half way.
Future<StickResult> loadFromStick(DownloadStore store, Directory stick) async {
  final result = StickResult();
  final folder = stickFolder(stick);
  final cat = await _readCatalog(folder);
  if (cat == null) throw const FileSystemException('no catalog');

  // Key statements first: they decide which records are trusted. Then
  // statuses (#117), and the statements inside them (only those a trusted
  // key made): whoever passed on a status passed those on too.
  final ownStatements = await relevantStatements(store.trust, cat.keys);
  final withOwn = store.trust.withStatements(ownStatements);
  final status = await PublisherStatus.checkAll(cat.status, withOwn);
  final seen = {for (final s in ownStatements) s.id};
  final statements = [
    ...ownStatements,
    for (final s in await relevantStatements(withOwn, [
      for (final st in status) ...st.keys,
    ]))
      if (seen.add(s.id)) s,
  ];
  try {
    result.keysChanged = await store.publishers.learn(statements);
  } on Object {
    // Not saved: they still apply to the records on this stick, but not
    // after a restart.
    result.keysNotSaved = true;
  }
  final trust = store.trust.withStatements(statements);
  // Attestations (labels only, #119): kept like those from a catalog.
  try {
    await store.learnAttestations(
      await Attestation.checkAll([
        ...cat.attestations,
        for (final st in status) ...st.attestations,
      ], trust),
    );
  } on Object {
    result.attestationsNotSaved = true;
  }
  try {
    await store.learnStatus(status);
  } on Object {
    result.statusNotSaved = true;
  }
  for (final raw in cat.records) {
    final r = await trust.check(raw);
    if (r == null) {
      result.notTrusted++;
      continue;
    }
    if (!ItemKind.values.any((k) => k.name == r.kind)) continue;
    // Only Lychnion's models: an added publisher's is not trusted (#67).
    if (!mayPublishKind(r.publisher, r.kind)) {
      result.notTrusted++;
      continue;
    }
    // A file the app does not open, or one over its cap: refused from
    // every publisher before a byte is copied (#115).
    if (recordFileProblem(r) != null) {
      result.refused.add('${r.id} ${r.version}');
      continue;
    }
    final item = CatalogItem.fromRecord(r);
    if (store.isTaken(item)) {
      result.taken++;
      continue;
    }
    // A usable install is replaced only by a newer version. A record on
    // disk that is no longer usable (its key was revoked, its files are
    // gone) also by the same version, but never by an older one.
    // Checked with the keys from this stick too: they may have revoked the
    // key of what is installed.
    final mine = store.installed(item.kind, item.id)?.record;
    final usable = mine != null && await trust.verify(mine)
        ? mine.version
        : null;
    final onDisk = usable ?? store.recordedVersion(item);
    if ((usable != null && !isOlder(usable, r.version)) ||
        (onDisk != null && isOlder(r.version, onDisk))) {
      result.notNewer++;
      continue;
    }
    try {
      if (await _install(store, item, r, folder, cat.urls)) {
        result.added++;
      } else {
        result.failed.add('${r.id} ${r.version}');
      }
    } on Object {
      // Disk full, the stick pulled out, or refused by the store.
      result.failed.add('${r.id} ${r.version}');
    }
  }
  return result;
}

/// Copies, checks and installs one item; false when a file on the stick
/// is missing or does not match. On any failure the item stays as it was.
Future<bool> _install(
  DownloadStore store,
  CatalogItem item,
  PackageRecord r,
  Directory folder,
  Map<Object?, Object?> urls,
) async {
  // Names that differ only in case are one file on macOS and Windows.
  // lychnion_format refuses such a record when it is read (#76); this
  // stays as a second guard right before files are written.
  final names = {for (final f in r.files) f.name.toLowerCase()};
  if (names.length != r.files.length) return false;
  final dir = store.dirFor(item.kind);
  await dir.create(recursive: true);
  final staged = <(File part, File target)>[];
  final kept = <(File backup, File target)>[];
  final placed = <File>[];
  var done = false;
  try {
    for (final f in r.files) {
      final source = _blobOnStick(folder, f, urls[f.sha256]);
      final target = File('${dir.path}/${f.name}');
      final part = File('${target.path}.part');
      if (source == null || source.lengthSync() != f.size) return false;
      staged.add((part, target));
      await source.copy(part.path);
      if (await sha256OfFile(part) != f.sha256) return false;
    }
    // The installed files go aside (`.tmp` is a name no record may use)
    // until the install is recorded.
    for (final (part, target) in staged) {
      if (target.existsSync()) {
        final backup = File('${target.path}.tmp');
        await _replace(target, backup);
        kept.add((backup, target));
      }
      await _replace(part, target);
      placed.add(target);
    }
    await store.markInstalled(item);
    done = true;
    return true;
  } finally {
    for (final (part, _) in staged) {
      if (part.existsSync()) await part.delete();
    }
    if (done) {
      for (final (backup, _) in kept) {
        if (backup.existsSync()) await backup.delete();
      }
    } else {
      for (final f in placed) {
        if (f.existsSync()) await f.delete();
      }
      for (final (backup, target) in kept) {
        if (backup.existsSync()) await _replace(backup, target);
      }
    }
  }
}

/// Renames [from] to [to], replacing [to] (Windows may not replace on
/// rename).
Future<void> _replace(File from, File to) async {
  try {
    await from.rename(to.path);
  } on FileSystemException {
    if (!to.existsSync()) rethrow;
    await to.delete();
    await from.rename(to.path);
  }
}

/// A plain file, not a link, a folder or a device.
bool _isFile(File f) =>
    FileSystemEntity.typeSync(f.path, followLinks: false) ==
    FileSystemEntityType.file;

/// The file of [f] on the stick: its `urls` entry when that is a path in
/// the folder, else `blobs/sha256/<hash>`; null when it is not there.
File? _blobOnStick(Directory folder, RecordFile f, Object? listed) {
  final candidates = [
    if (listed is String &&
        !listed.contains('..') &&
        !listed.startsWith('/') &&
        !(Uri.tryParse(listed)?.hasScheme ?? true))
      listed,
    'blobs/sha256/${f.sha256}',
  ];
  for (final c in candidates) {
    final file = File('${folder.path}/$c');
    if (_isFile(file)) return file;
  }
  return null;
}

/// The records and `urls` of the catalog in [folder]; null when there is
/// none. Throws [UnreadableStick] when it is there but cannot be read.
Future<CatalogDocument?> _readCatalog(Directory folder) async {
  final file = File('${folder.path}/catalog.json');
  if (!file.existsSync()) return null;
  if (file.lengthSync() > maxCatalogBytes) {
    throw const UnreadableStick('too large');
  }
  try {
    return CatalogDocument.parse(await file.readAsString());
  } on CatalogFormatException catch (e) {
    throw UnreadableStick(e.notJson ? 'not JSON' : 'not a format 2 catalog');
  }
}

PackageRecord? _shape(Object? raw) {
  try {
    return PackageRecord.fromJson((raw as Map).cast());
  } on Object {
    return null;
  }
}
