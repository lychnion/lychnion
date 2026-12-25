// A bundled guide newer than the download of the same id is the one used:
// corrected safety lines in an app update reach people without a network.
// So is the bundled guide when the download cannot be opened.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/app/text_delegates.dart';
import 'package:lychnion/app/versions.dart';
import 'package:lychnion/download/catalog.dart';
import 'package:lychnion/download/download_manager.dart';
import 'package:lychnion/download/download_store.dart';
import 'package:lychnion/download/downloads_screen.dart';
import 'package:lychnion/knowledge/bundled_packages.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion_format/lychnion_format.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart' as pi;
import 'package:sqlite3/sqlite3.dart';

const _id = 'jp.bousai.core';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late SimpleKeyPair key;
  late TrustedKeys trust;
  late Directory tmp;
  late DownloadStore store;

  setUpAll(() async {
    key = await Ed25519().newKeyPair();
    trust = TrustedKeys({
      'lychnion': [await publicKeyOf(key)],
    });
  });
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('lychnion-newer');
    store = DownloadStore(Directory('${tmp.path}/s'), trust: trust);
  });
  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      null,
    );
    await tmp.delete(recursive: true);
  });

  /// The real guide with another version number.
  Uint8List guide(String version) {
    final f = File('assets/packages/$_id.sqlite').copySync('${tmp.path}/g');
    final db = sqlite3.open(f.path)
      ..execute("UPDATE meta SET value = ? WHERE key = 'version'", [version]);
    db.close();
    return f.readAsBytesSync();
  }

  /// The app bundles the guide with [version].
  /// The guides [broken] cannot be read.
  void bundle(String version, {Set<String> broken = const {}}) {
    final bytes = guide(version);
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (
      message,
    ) async {
      final name = utf8.decode(message!.buffer.asUint8List());
      if (name == 'assets/packages/$_id.sqlite') {
        return ByteData.sublistView(bytes);
      }
      final other = File(name);
      return other.existsSync() && !broken.any(name.contains)
          ? ByteData.sublistView(other.readAsBytesSync())
          : null;
    });
  }

  Future<CatalogItem> download(
    String version, {
    String id = _id,
    Uint8List? content,
    SimpleKeyPair? by,
  }) async {
    final bytes = content ?? guide(version);
    final record = await PackageRecord.sign({
      'format': 1,
      'id': id,
      'kind': 'package',
      'version': version,
      'publisher': 'lychnion',
      'title': {'en': id == _id ? 'Disasters' : id},
      'files': [
        {
          'name': '$id.sqlite',
          'size': bytes.length,
          'sha256': sha256.convert(bytes).toString(),
        },
      ],
      'signed': '2026-12-20T09:00:00+09:00',
    }, by ?? key);
    final f = File('${store.dirFor(ItemKind.package).path}/$id.sqlite');
    await f.create(recursive: true);
    await f.writeAsBytes(bytes);
    final item = CatalogItem.fromRecord(record);
    await store.markInstalled(item);
    return item;
  }

  Future<String> used() async =>
      (await store.bundledPackageSource(_id, '$_id.sqlite')).path;
  final isBundled = contains('/bundled/packages/');
  final isDownload = isNot(isBundled);

  test('a newer bundled guide is used; the download stays on disk', () async {
    bundle('2026.12.5');
    await download('2026.12.4');
    expect(await used(), isBundled);
    expect(store.installed(ItemKind.package, _id)!.version, '2026.12.4');
    expect(
      File('${store.dirFor(ItemKind.package).path}/$_id.sqlite').existsSync(),
      isTrue,
    );
  });

  test('version parts are compared as numbers', () async {
    bundle('2026.12.10');
    await download('2026.12.9');
    expect(await used(), isBundled);
  });

  test('a download with a higher number is used', () async {
    bundle('2026.12.9');
    await download('2026.12.10');
    expect(await used(), isDownload);
  });

  test('a download of the same version is used', () async {
    bundle('2026.12.5');
    await download('2026.12.5');
    expect(await used(), isDownload);
  });

  test('says why the download is not used', () async {
    bundle('2026.12.5');
    expect(await store.bundledDownloadNotUsed(_id), isNull);
    await download('2026.12.4');
    final src = await store.bundledPackageSource(_id, '$_id.sqlite');
    expect(src.notUsed, DownloadNotUsed.older);
    expect(src.shadowed, isNull);
    expect(await store.bundledDownloadNotUsed(_id), DownloadNotUsed.older);
    // Updated in Downloads: used again.
    await download('2026.12.6');
    expect(await used(), isDownload);
    expect(await store.bundledDownloadNotUsed(_id), isNull);
  });

  test('a deleted download does not come back', () async {
    bundle('2026.12.5');
    final item = await download('2026.12.4');
    await used();
    await store.delete(item);
    expect(store.installed(ItemKind.package, _id), isNull);
    expect(await used(), isBundled);
    expect(await store.bundledDownloadNotUsed(_id), isNull);
    // Reading the bundled guide installs nothing.
    expect(store.allInstalled(ItemKind.package), isEmpty);
  });

  test(
    'a bundled file that cannot be read leaves the download in use',
    () async {
      binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        (_) async => null,
      );
      await download('2026.12.4');
      expect(await used(), isDownload);
      // Not remembered: read again once it can be.
      bundle('2026.12.5');
      expect(await used(), isBundled);
    },
  );

  test('the bundled file is copied once, not under a reader', () async {
    bundle('2026.12.5');
    final file = File(await store.copyBundled('packages', '$_id.sqlite'));
    await file.writeAsString('open elsewhere');
    await store.copyBundled('packages', '$_id.sqlite');
    expect(await file.readAsString(), 'open elsewhere');
  });

  test('Settings and the first-start notices show the version used', () async {
    pi.PackageInfo.setMockInitialValues(
      appName: 'Lychnion',
      packageName: 'com.lychnion.app',
      version: '0.1.0',
      buildNumber: '7',
      buildSignature: '',
    );
    Future<String> shown() async {
      final v = await Versions.load(
        'en',
        bundled: () => builtInPackageInfo(from: store),
        from: store,
      );
      return v.data.singleWhere((r) => r.$1 == 'Disasters').$2;
    }

    bundle('2026.12.5');
    await download('2026.12.4');
    expect(await shown(), '2026.12.5');
    await download('2026.12.6');
    expect(await shown(), '2026.12.6');
  });

  test('one broken guide does not hide the version of the others', () async {
    pi.PackageInfo.setMockInitialValues(
      appName: 'Lychnion',
      packageName: 'com.lychnion.app',
      version: '0.1.0',
      buildNumber: '7',
      buildSignature: '',
    );
    bundle('2026.12.5', broken: {'jp.outdoor.hiking'});
    await download('2026.12.4');
    await download(
      '9999.1.1',
      id: 'jp.outdoor.hiking',
      content: utf8.encode('not a guide'),
    );
    final infos = await builtInPackageInfo(from: store);
    expect(infos.map((p) => p.id), [
      for (final id in bundledPackages)
        if (id != 'jp.outdoor.hiking') id,
    ]);
    final v = await Versions.load(
      'en',
      bundled: () async => infos,
      from: store,
    );
    expect(v.data, contains(('Disasters', '2026.12.5')));
  });

  test('older and signed without safety-lines: the signer is named', () async {
    final data = await Ed25519().newKeyPair();
    store = DownloadStore(
      store.root,
      trust: trust.withStatements([
        await KeyStatement.grant(
          publisher: 'lychnion',
          granter: key,
          newKey: data,
          scope: [KeyScope.data],
          signed: '2026-12-01T09:00:00+09:00',
        ),
      ]),
    );
    bundle('2026.12.5');
    await download('2026.12.4', by: data);
    expect(await used(), isBundled);
    expect(await store.bundledDownloadNotUsed(_id), DownloadNotUsed.signer);
  });

  /// Files the app cannot open, as large as the record says.
  Uint8List damaged(String version) {
    // Only the passages: the name and version can still be read.
    final f = File('${tmp.path}/g')..writeAsBytesSync(guide(version));
    final db = sqlite3.open(f.path)
      ..execute('UPDATE passages SET source_id = ?', ['gone']);
    db.close();
    return f.readAsBytesSync();
  }

  Uint8List laterFormat(String version) {
    final f = File('${tmp.path}/g')..writeAsBytesSync(guide(version));
    final db = sqlite3.open(f.path)
      ..execute('ALTER TABLE alerts RENAME TO safety_lines');
    db.close();
    return f.readAsBytesSync();
  }

  for (final (what, content) in [
    ('not a database', (String _) => Uint8List(4096)),
    ('damaged passages', damaged),
    ('a later format', laterFormat),
  ]) {
    test('a download that cannot be opened ($what): bundled is used', () async {
      bundle('2026.12.5');
      await download('2026.12.6', content: content('2026.12.6'));
      final src = await store.bundledPackageSource(_id, '$_id.sqlite');
      expect(src.path, isBundled);
      expect(src.notUsed, DownloadNotUsed.unreadable);
      expect(src.error, isNotEmpty);
      expect(
        await store.bundledDownloadNotUsed(_id),
        DownloadNotUsed.unreadable,
      );
      // Its official safety lines are there.
      expect(KnowledgePackage.open(src.path).alerts, isNotEmpty);
      final infos = await builtInPackageInfo(from: store);
      expect(infos.singleWhere((p) => p.id == _id).version, '2026.12.5');
      // The download stays.
      expect(store.installed(ItemKind.package, _id)!.version, '2026.12.6');
    });
  }

  test('damaged while the app runs, then downloaded again', () async {
    bundle('2026.12.5');
    await download('2026.12.6');
    expect(await used(), isDownload);
    final f = File('${store.dirFor(ItemKind.package).path}/$_id.sqlite');
    await f.writeAsBytes(Uint8List(await f.length()));
    expect(await used(), isBundled);
    await download('2026.12.6');
    expect(await used(), isDownload);
  });

  test('neither copy can be opened: no error, the guide is left out', () async {
    bundle('2026.12.5', broken: {'jp.outdoor.hiking'});
    await download(
      '9999.1.1',
      id: 'jp.outdoor.hiking',
      content: Uint8List(4096),
    );
    final src = await store.bundledPackageSource(
      'jp.outdoor.hiking',
      'jp.outdoor.hiking.sqlite',
    );
    // As before: opening it fails, and Ask skips and logs it.
    expect(src.path, isDownload);
    expect(src.notUsed, isNull);
  });

  for (final lang in ['en', 'ja']) {
    testWidgets(
      'Downloads ($lang) says that a damaged file is not used, until it is '
      'downloaded again',
      (t) async {
        final manager = DownloadManager.forTest(store);
        addTearDown(manager.dispose);
        late CatalogItem item;
        await t.runAsync(() async {
          bundle('2026.12.5');
          item = await download('2026.12.6', content: damaged('2026.12.6'));
          await manager.refreshCatalog();
          await store.bundledDownloadNotUsed(_id);
        });
        Future<void> settle() async {
          for (var i = 0; i < 5; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await t.pump();
          }
        }

        Widget app(Key key) => MaterialApp(
          key: key,
          locale: Locale(lang),
          localizationsDelegates: appTextDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DownloadsScreen(manager: manager),
        );
        await t.pumpWidget(app(const ValueKey(1)));
        await settle();
        final says = find.text(
          lookupAppLocalizations(Locale(lang)).downloadsNotUsedUnreadable,
        );
        expect(says, findsOneWidget);
        // The same record again, with the file repaired.
        await t.runAsync(() async {
          final f = File('${store.dirFor(ItemKind.package).path}/$_id.sqlite');
          final good = guide('2026.12.6');
          expect(good.length, await f.length());
          await f.writeAsBytes(good);
          await store.markInstalled(item);
          await manager.refreshCatalog();
        });
        await settle();
        expect(says, findsNothing);
      },
    );
  }

  for (final (lang, version, says) in [
    ('en', '2026.12.4', true),
    ('ja', '2026.12.4', true),
    ('en', '2026.12.5', false),
  ]) {
    testWidgets('Downloads ($lang) with $version: '
        '${says ? 'says it is not used' : 'nothing to say'}', (t) async {
      final manager = DownloadManager.forTest(store);
      addTearDown(manager.dispose);
      await t.runAsync(() async {
        bundle('2026.12.5');
        await download(version);
        await manager.refreshCatalog();
        // Real file reads, which the fake clock below would not finish.
        await store.bundledDownloadNotUsed(_id);
      });
      await t.pumpWidget(
        MaterialApp(
          locale: Locale(lang),
          localizationsDelegates: appTextDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DownloadsScreen(manager: manager),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      final l = lookupAppLocalizations(Locale(lang));
      expect(find.textContaining(l.downloadsInstalled), findsWidgets);
      expect(
        find.text(l.downloadsNotUsedOlder),
        says ? findsOneWidget : findsNothing,
      );
    });
  }
}
