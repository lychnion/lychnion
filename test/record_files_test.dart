// Files a record may have, and how large (lychnion/lychnion#115): a record
// with a file the app does not open, or a file over the cap of its kind, is
// refused as a whole, from every publisher, Lychnion included, in catalogs,
// on USB sticks, when installing and loading, and when publishing.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/download/catalog.dart';
import 'package:lychnion/download/download_manager.dart';
import 'package:lychnion/download/download_store.dart';
import 'package:lychnion/download/publisher_list.dart';
import 'package:lychnion/download/stick.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion/publish/local_publisher.dart';
import 'package:lychnion/publish/publish.dart';
import 'package:lychnion_format/lychnion_format.dart';

const city = 'jp.city.test';

void main() {
  late Directory tmp;
  late SimpleKeyPair lychnionKey, cityKey;
  late TrustedKeys trust;

  setUpAll(() async {
    lychnionKey = await Ed25519().newKeyPair();
    cityKey = await Ed25519().newKeyPair();
    trust = TrustedKeys({
      'lychnion': [await publicKeyOf(lychnionKey)],
      city: [await publicKeyOf(cityKey)],
    });
  });
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('lychnion-record-files');
  });
  tearDown(() => tmp.delete(recursive: true));

  /// A record of [id] whose files hold [files]; [sizes] signs other sizes
  /// than the real ones.
  Future<PackageRecord> record(
    String id,
    String kind,
    Map<String, List<int>> files, {
    String publisher = 'lychnion',
    String? role,
    Map<String, int> sizes = const {},
  }) => PackageRecord.sign({
    'format': 1,
    'id': id,
    'kind': kind,
    'role': ?role,
    'version': '1',
    'publisher': publisher,
    'title': {'en': id},
    'files': [
      for (final e in files.entries)
        {
          'name': e.key,
          'size': sizes[e.key] ?? e.value.length,
          'sha256': sha256.convert(e.value).toString(),
        },
    ],
    'signed': '2026-12-16T09:00:00+09:00',
  }, publisher == 'lychnion' ? lychnionKey : cityKey);

  final g = utf8.encode('guide');

  /// A guide with a stray file next to its `.sqlite`.
  Future<PackageRecord> withStray(String publisher) => record(
    'jp.g',
    'package',
    {'jp.g.sqlite': g, 'jp.g.so': utf8.encode('native code')},
    publisher: publisher,
  );

  /// A guide signed as one byte over the cap.
  Future<PackageRecord> oversized(String publisher) => record(
    'jp.big',
    'package',
    {'jp.big.sqlite': g},
    publisher: publisher,
    sizes: {'jp.big.sqlite': FileCaps.guide + 1},
  );

  group('catalog', () {
    test('leaves out a record with an unknown file or an oversized file, '
        'from Lychnion and from an added publisher', () async {
      final ok = await record('jp.ok', 'package', {'jp.ok.sqlite': g});
      final c = await Catalog.parse(
        jsonEncode({
          'format': 2,
          'records': [
            ok.json,
            (await withStray('lychnion')).json,
            (await oversized(city)).json,
            (await record('jp.city.map', 'map', {
              'jp.city.map.pmtiles': g,
              'jp.city.map.sites.sqlite': g,
              'jp.city.map.wasm': g,
            }, publisher: city)).json,
          ],
        }),
        trust: trust,
      );
      expect(c.items.map((i) => i.id), ['jp.ok']);
      expect(c.rejected, [
        'jp.g: a file the app does not open',
        'jp.big: a file over its size cap',
        'jp.city.map: a file the app does not open',
      ]);
    });

    test('an added publisher may ship every part of a map', () async {
      final c = await Catalog.parse(
        jsonEncode({
          'format': 2,
          'records': [
            (await record('jp.city.map', 'map', {
              for (final part in [
                'pmtiles',
                'contours.pmtiles',
                'sites.sqlite',
                'routes.bin',
                'inundation.mbtiles',
              ])
                'jp.city.map.$part': utf8.encode(part),
            }, publisher: city)).json,
          ],
        }),
        trust: trust,
      );
      expect(c.rejected, isEmpty);
      expect(c.items.single.files, hasLength(5));
    });

    test('every record in the bundled catalog (real ones) is accepted', () {
      final doc = jsonDecode(
        File('assets/downloads/catalog.json').readAsStringSync(),
      ) as Map;
      final records = doc['records'] as List;
      expect(records, isNotEmpty);
      for (final raw in records) {
        final r = PackageRecord.fromJson((raw as Map).cast());
        expect(recordFileProblem(r), isNull, reason: r.id);
      }
    });
  });

  group('install and load', () {
    test('a refused record is never installed, from Lychnion too', () async {
      final s = DownloadStore(tmp, trust: trust);
      final dir = s.dirFor(ItemKind.package)..createSync(recursive: true);
      File('${dir.path}/jp.g.sqlite').writeAsBytesSync(g);
      File('${dir.path}/jp.g.so').writeAsStringSync('native code');
      await expectLater(
        s.markInstalled(CatalogItem.fromRecord(await withStray('lychnion'))),
        throwsA(
          isA<RefusedFiles>().having(
            (e) => e.problem,
            'problem',
            RecordFileProblem.unknownFile,
          ),
        ),
      );
      expect(s.allInstalled(ItemKind.package), isEmpty);
    });

    test('one installed by an older build is never loaded', () async {
      final s = DownloadStore(tmp, trust: trust);
      final r = await withStray('lychnion');
      final dir = s.dirFor(ItemKind.package)..createSync(recursive: true);
      File('${dir.path}/jp.g.sqlite').writeAsBytesSync(g);
      File('${dir.path}/jp.g.so').writeAsStringSync('native code');
      File('${dir.path}/jp.g.installed.json').writeAsStringSync(
        jsonEncode({'format': DownloadStore.markerFormat, 'record': r.json}),
      );
      await s.verifyInstalled();
      expect(s.installed(ItemKind.package, 'jp.g'), isNull);
      expect(s.allInstalled(ItemKind.package), isEmpty);
    });
  });

  group('download', () {
    const connectivity = MethodChannel(
      'dev.fluttercommunity.plus/connectivity',
    );
    late HttpServer server;
    final hits = <String>[];
    HttpOverrides? httpBefore;

    setUpAll(() async {
      httpBefore = HttpOverrides.current;
      TestWidgetsFlutterBinding.ensureInitialized();
      HttpOverrides.global = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(connectivity, (call) async => ['wifi']);
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        hits.add(req.uri.path);
        req.response.add(g);
        await req.response.close();
      });
    });
    tearDownAll(() async {
      await server.close(force: true);
      HttpOverrides.global = httpBefore;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(connectivity, null);
    });
    setUp(hits.clear);

    /// Downloads [r]: its error, and whether it was installed.
    Future<(String?, bool)> download(PackageRecord r) async {
      final store = DownloadStore(tmp, trust: trust);
      final m = DownloadManager.forTest(store);
      addTearDown(m.dispose);
      final item = CatalogItem.fromRecord(r, {
        for (final f in r.files)
          f.sha256: ['http://127.0.0.1:${server.port}/${f.name}'],
      });
      m.catalog = Catalog([item]);
      await m.download(item);
      return (
        m.stateOf(item).error,
        store.installed(item.kind, item.id) != null,
      );
    }

    test('an oversized file is refused before a byte is fetched', () async {
      for (final p in ['lychnion', city]) {
        expect(await download(await oversized(p)), (
          'too-large',
          false,
        ), reason: p);
      }
      expect(hits, isEmpty);
    });

    test('an unknown file is refused before a byte is fetched', () async {
      for (final p in ['lychnion', city]) {
        expect(await download(await withStray(p)), ('files', false), reason: p);
      }
      expect(hits, isEmpty);
    });

    test('an accepted record is fetched (the server works)', () async {
      final ok = await record('jp.ok', 'package', {'jp.ok.sqlite': g});
      expect(await download(ok), (null, true));
      expect(hits, ['/jp.ok.sqlite']);
    });

    test('the refusals have their own text, in English and Japanese', () {
      for (final lang in ['en', 'ja']) {
        final l = lookupAppLocalizations(Locale(lang));
        expect(l.downloadsErrorFiles, isNotEmpty);
        expect(l.downloadsErrorTooLarge, isNotEmpty);
        expect(l.stickRefusedItems('jp.g 1'), contains('jp.g 1'));
        expect(l.publishErrorSize('x'), contains('x'));
      }
      final en = lookupAppLocalizations(const Locale('en'));
      final ja = lookupAppLocalizations(const Locale('ja'));
      expect(en.downloadsErrorFiles, isNot(ja.downloadsErrorFiles));
      expect(
        DownloadManager.errorCodeOf(
          RefusedFiles('x', RecordFileProblem.tooLarge),
        ),
        'too-large',
      );
    });
  });

  group('USB stick', () {
    test(
      'loading refuses such records before copying, and names them',
      () async {
        final folder = stickFolder(Directory('${tmp.path}/stick'));
        final records = [
          await record('jp.ok', 'package', {'jp.ok.sqlite': g}),
          await withStray('lychnion'),
          await oversized(city),
        ];
        final blobs = Directory('${folder.path}/blobs/sha256')
          ..createSync(recursive: true);
        for (final r in records) {
          for (final f in r.files) {
            File('${blobs.path}/${f.sha256}').writeAsBytesSync(
              f.name.endsWith('.so') ? utf8.encode('native code') : g,
            );
          }
        }
        File('${folder.path}/catalog.json').writeAsStringSync(
          jsonEncode({
            'format': 2,
            'records': [for (final r in records) r.json],
          }),
        );
        final s = DownloadStore(Directory('${tmp.path}/app'), trust: trust);
        final l = await loadFromStick(s, Directory('${tmp.path}/stick'));
        expect(l.added, 1);
        expect(l.refused, ['jp.g 1', 'jp.big 1']);
        expect(s.installed(ItemKind.package, 'jp.g'), isNull);
        expect(
          File('${s.dirFor(ItemKind.package).path}/jp.g.so').existsSync(),
          isFalse,
        );

        // Copying to the stick drops them from its catalog.
        await copyToStick(s, Directory('${tmp.path}/stick'));
        final after = jsonDecode(
          File('${folder.path}/catalog.json').readAsStringSync(),
        ) as Map;
        expect(
          [for (final r in after['records'] as List) (r as Map)['id']],
          ['jp.ok'],
        );
      },
    );
  });

  group('publish', () {
    late Directory pubDir;
    late DownloadStore store;
    late LocalPublisher me;
    setUp(() async {
      pubDir = Directory('${tmp.path}/publisher');
      store = DownloadStore(
        Directory('${tmp.path}/app'),
        publishers: PublisherList(File('${tmp.path}/app/publishers.json')),
      );
      me = await LocalPublisher.create(pubDir, name: 'jp.city.kobe');
    });

    Future<String> refusal(String id, Map<String, int> files) async {
      final src = Directory('${tmp.path}/src')..createSync();
      final list = <File>[];
      for (final e in files.entries) {
        final f = File('${src.path}/${e.key}');
        final raf = f.openSync(mode: FileMode.write);
        raf
          ..setPositionSync(e.value - 1)
          ..writeByteSync(1)
          ..closeSync();
        list.add(f);
      }
      try {
        await publish(
          PublishRequest(
            kind: ItemKind.map,
            id: id,
            version: '1',
            titles: const {'en': 'Map'},
            files: list,
          ),
          publisher: me,
          store: store,
          publisherDir: pubDir,
        );
      } on PublishError catch (e) {
        return '${e.code} ${e.detail}';
      }
      return 'published';
    }

    test('a file the app does not open is refused', () async {
      expect(
        await refusal('jp.m', {
          'jp.m.pmtiles': 3,
          'jp.m.sites.sqlite': 3,
          'jp.m.geojson': 3,
        }),
        'files jp.m.geojson',
      );
    });

    test('a file over its cap is refused before it is copied', () async {
      // Sparse: no disk space used.
      expect(
        await refusal('jp.m', {
          'jp.m.pmtiles': 3,
          'jp.m.sites.sqlite': FileCaps.sites + 1,
        }),
        'size jp.m.sites.sqlite',
      );
      expect(store.dirFor(ItemKind.map).existsSync(), isFalse);
    });
  });
}
