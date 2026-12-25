// Which items may be passed on (docs/distribution.md, lychnion/lychnion#122).
//
// Restricted items will use a record format this version does not know. It
// must neither install such an item nor pass it on, by any way, although the
// signature is right. A new field in a format-1 record does not do that.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/base/base_library.dart';
import 'package:lychnion/download/catalog.dart';
import 'package:lychnion/download/download_store.dart';
import 'package:lychnion/download/stick.dart';
import 'package:lychnion_format/lychnion_format.dart';

void main() {
  const id = 'jp.a';
  final data = utf8.encode('aaa');
  final hash = sha256.convert(data).toString();
  late SimpleKeyPair key;
  late TrustedKeys trust;
  late Directory tmp, stick;

  /// A record of [id] with [fields] too, with a valid signature.
  Future<Map<String, Object?>> signed(Map<String, Object?> fields) async {
    final j = <String, Object?>{
      'format': 1,
      'id': id,
      'kind': 'package',
      'version': '1',
      'publisher': 'lychnion',
      'title': {'en': 'A'},
      'files': [
        {'name': '$id.sqlite', 'size': data.length, 'sha256': hash},
      ],
      'signed': '2026-12-25T09:00:00+09:00',
      'key': recordKeyIdOf((await key.extractPublicKey()).bytes),
      ...fields,
    };
    final s = await Ed25519().sign(utf8.encode(canonicalJson(j)), keyPair: key);
    return {...j, 'signature': base64UrlEncode(s.bytes).replaceAll('=', '')};
  }

  String catalogOf(Map<String, Object?> record) => jsonEncode({
    'format': 2,
    'records': [record],
    'urls': {hash: 'blobs/sha256/$hash'},
  });

  /// Puts [record] and its file on the stick, as another device would.
  void putOnStick(Map<String, Object?> record) {
    File('${stick.path}/lychnion/catalog.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(catalogOf(record));
    File('${stick.path}/lychnion/blobs/sha256/$hash')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data);
  }

  List<Object?> recordsOnStick() =>
      (jsonDecode(
            File('${stick.path}/lychnion/catalog.json').readAsStringSync(),
          ) as Map)['records']
          as List;

  DownloadStore store(String name) =>
      DownloadStore(Directory('${tmp.path}/$name'), trust: trust);

  setUp(() async {
    key = await Ed25519().newKeyPair();
    trust = TrustedKeys({
      'lychnion': [await publicKeyOf(key)],
    });
    tmp = await Directory.systemTemp.createTemp('lychnion-sharing');
    stick = Directory('${tmp.path}/stick')..createSync();
  });
  tearDown(() => tmp.delete(recursive: true));

  group('a record of an unknown format', () {
    late Map<String, Object?> record;
    setUp(() async => record = await signed({'format': 2}));

    test('is not listed from any catalog', () async {
      final c = await Catalog.parse(catalogOf(record), trust: trust);
      expect(c.items, isEmpty);
      expect(c.rejected, hasLength(1));
    });

    test('is not installed from a stick', () async {
      putOnStick(record);
      final s = store('here');
      final r = await loadFromStick(s, stick);
      expect((r.added, r.notTrusted), (0, 1));
      expect(s.allInstalled(ItemKind.package), isEmpty);
      expect(
        File('${s.dirFor(ItemKind.package).path}/$id.sqlite').existsSync(),
        isFalse,
      );
    });

    test('is not carried on by a copy to the stick', () async {
      putOnStick(record);
      await copyToStick(store('here'), stick);
      expect(recordsOnStick(), isEmpty);
      expect(
        File('${stick.path}/lychnion/blobs/sha256/$hash').existsSync(),
        isFalse,
      );
    });

    test('leaves the free version before it installed and shared', () async {
      final free = await signed({});
      putOnStick(free);
      final s = store('here');
      expect((await loadFromStick(s, stick)).added, 1);
      putOnStick(await signed({'format': 2, 'version': '2'}));
      expect((await loadFromStick(s, stick)).added, 0);
      expect(s.installed(ItemKind.package, id)!.version, '1');
      expect(BaseLibrary(s).catalog()['records'], [free]);
    });

    // As a newer version of the app would leave it, before a downgrade.
    test('is not used or passed on when it is installed already', () async {
      final s = store('here');
      final dir = s.dirFor(ItemKind.package)..createSync(recursive: true);
      File('${dir.path}/$id.sqlite').writeAsBytesSync(data);
      File('${dir.path}/$id.installed.json').writeAsStringSync(
        jsonEncode({'format': DownloadStore.markerFormat, 'record': record}),
      );
      await s.verifyInstalled();
      expect(s.installed(ItemKind.package, id), isNull);
      // Bases and phones sharing nearby serve this library.
      final library = BaseLibrary(s);
      expect(library.catalog()['records'], isEmpty);
      expect(library.blob(hash), isNull);
      await copyToStick(s, stick);
      expect(recordsOnStick(), isEmpty);
    });
  });

  // Why a restriction must never be only a field in a format-1 record.
  test('a new field in a format 1 record stops nothing', () async {
    final record = await signed({
      'requires': ['restricted'],
      'redistribution': 'none',
    });
    putOnStick(record);
    final s = store('here');
    expect((await loadFromStick(s, stick)).added, 1);
    final library = BaseLibrary(s);
    expect(library.catalog()['records'], [record]);
    expect(library.blob(hash), isNotNull);
    stick = Directory('${tmp.path}/stick2')..createSync();
    await copyToStick(s, stick);
    expect(recordsOnStick(), [record]);
  });
}
