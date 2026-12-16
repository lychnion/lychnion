import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:lychnion/app/settings.dart';
import 'package:lychnion/download/catalog.dart';
import 'package:lychnion/download/download_store.dart';
import 'package:lychnion/map/map_area.dart';
import 'package:lychnion_format/lychnion_format.dart';
import 'package:sqlite3/sqlite3.dart';

import 'download_test.dart' show signedRecord;

/// Boxes of the real areas (lychnion-data/maps/*.json).
const tokyoBox = [139.67, 35.62, 139.8, 35.73];
const nishinomiyaBox = [135.2, 34.66, 135.48, 34.88];
const kushimotoBox = [135.66, 33.43, 135.9, 33.56];

const tokyoStation = LatLng(35.6812, 139.7671);
const nishinomiyaStation = LatLng(34.7376, 135.3416);
const sapporo = LatLng(43.0687, 141.3508);

MapArea area(String id, List<double>? bbox, {int installedDay = 1}) => MapArea(
  id: id,
  titles: {'en': id},
  paths: (
    pmtiles: '$id.pmtiles',
    sites: '$id.sites.sqlite',
    routes: null,
    inundation: null,
  ),
  installedAt: DateTime.utc(2026, 12, installedDay),
  bbox: bbox,
);

void main() {
  // Ids sort as kushimoto < nishinomiya < tokyo-central, the order that hid
  // Tokyo before (lychnion/lychnion#149). Tokyo was installed last.
  final kushimoto = area('jp.map.kushimoto', kushimotoBox, installedDay: 1);
  final nishinomiya = area(
    'jp.map.nishinomiya',
    nishinomiyaBox,
    installedDay: 2,
  );
  final tokyo = area('jp.map.tokyo-central', tokyoBox, installedDay: 3);
  final all = [kushimoto, nishinomiya, tokyo];

  group('chooseMapArea', () {
    test('no areas: none', () {
      expect(chooseMapArea(const [], here: tokyoStation), isNull);
    });

    test('a position inside one area chooses it, not the first id', () {
      expect(chooseMapArea(all, here: tokyoStation)!.id, tokyo.id);
      expect(chooseMapArea(all, here: nishinomiyaStation)!.id, nishinomiya.id);
      // Also against the area used last.
      expect(
        chooseMapArea(
          all,
          here: tokyoStation,
          last: kushimoto.id,
          lastAt: DateTime.utc(2026, 12, 10),
        )!.id,
        tokyo.id,
      );
    });

    test('just outside the box (within about 5 km) still counts', () {
      const nearTokyo = LatLng(35.6, 139.7); // 0.02° south of the box
      expect(
        chooseMapArea(all, here: nearTokyo, last: kushimoto.id)!.id,
        tokyo.id,
      );
    });

    test('overlapping areas: the smallest box that holds the position', () {
      final kanto = area('jp.map.kanto', [138.5, 34.8, 140.9, 37.0]);
      expect(chooseMapArea([kanto, tokyo], here: tokyoStation)!.id, tokyo.id);
      // Inside the box beats within the margin of a smaller one.
      const justOutsideTokyo = LatLng(35.6, 139.7);
      expect(
        chooseMapArea([kanto, tokyo], here: justOutsideTokyo)!.id,
        kanto.id,
      );
    });

    test('an area without a box only when no box holds the position', () {
      final anywhere = area('jp.map.anywhere', null);
      expect(
        chooseMapArea([anywhere, ...all], here: tokyoStation)!.id,
        tokyo.id,
      );
      expect(chooseMapArea([anywhere, ...all], here: sapporo)!.id, anywhere.id);
    });

    test('a position outside all areas keeps the area used last', () {
      expect(
        chooseMapArea(
          all,
          here: sapporo,
          last: nishinomiya.id,
          lastAt: DateTime.utc(2026, 12, 10),
        )!.id,
        nishinomiya.id,
      );
    });

    test('no position keeps the area used last', () {
      expect(
        chooseMapArea(
          all,
          last: nishinomiya.id,
          lastAt: DateTime.utc(2026, 12, 10),
        )!.id,
        nishinomiya.id,
      );
    });

    test('no position: an area installed since then wins', () {
      // Kushimoto used on day 2; Tokyo downloaded on day 3.
      expect(
        chooseMapArea(
          all,
          last: kushimoto.id,
          lastAt: DateTime.utc(2026, 12, 2, 12),
        )!.id,
        tokyo.id,
      );
    });

    test('no position and nothing used before: the newest area', () {
      expect(chooseMapArea(all)!.id, tokyo.id);
      expect(chooseMapArea(all, here: sapporo)!.id, tokyo.id);
    });

    test('the area used last, once deleted, gives way to the newest', () {
      expect(
        chooseMapArea(
          [kushimoto, nishinomiya],
          last: tokyo.id,
          lastAt: DateTime.utc(2026, 12, 10),
        )!.id,
        nishinomiya.id,
      );
    });

    test('the area shown stays at the edge of two areas (no flip-flop)', () {
      // Two neighbours of the same size that overlap; the position jitters
      // at their border.
      final west = area('jp.map.west', [139.0, 35.0, 139.5, 36.0]);
      final east = area('jp.map.east', [139.48, 35.0, 139.98, 36.0]);
      const inBoth = LatLng(35.5, 139.49);
      const justEast = LatLng(35.5, 139.52); // within west's margin
      expect(
        chooseMapArea([west, east], here: inBoth, current: west.id)!.id,
        west.id,
      );
      expect(
        chooseMapArea([west, east], here: justEast, current: west.id)!.id,
        west.id,
      );
      expect(
        chooseMapArea([west, east], here: inBoth, current: east.id)!.id,
        east.id,
      );
      // Out of west's margin: east.
      const wellEast = LatLng(35.5, 139.7);
      expect(
        chooseMapArea([west, east], here: wellEast, current: west.id)!.id,
        east.id,
      );
    });

    test('a smaller area at the position beats the one shown', () {
      final kanto = area('jp.map.kanto', [138.5, 34.8, 140.9, 37.0]);
      expect(
        chooseMapArea(
          [kanto, tokyo],
          here: tokyoStation,
          current: kanto.id,
        )!.id,
        tokyo.id,
      );
      // The one shown is not kept outside its margin.
      expect(
        chooseMapArea(all, here: tokyoStation, current: kushimoto.id)!.id,
        tokyo.id,
      );
    });

    test('no position: an updated area counts as newly installed', () {
      // Nishinomiya was used last; Kushimoto updated after that.
      final updated = area('jp.map.kushimoto', kushimotoBox, installedDay: 12);
      expect(
        chooseMapArea(
          [updated, nishinomiya, tokyo],
          last: nishinomiya.id,
          lastAt: DateTime.utc(2026, 12, 10),
        )!.id,
        updated.id,
      );
    });

    test('an area chosen by hand wins over the position', () {
      expect(
        chooseMapArea(all, here: tokyoStation, pinned: kushimoto.id)!.id,
        kushimoto.id,
      );
      expect(chooseMapArea(all, pinned: kushimoto.id)!.id, kushimoto.id);
    });

    test('an area chosen by hand, once deleted, no longer counts', () {
      expect(
        chooseMapArea(
          [kushimoto, nishinomiya],
          here: nishinomiyaStation,
          pinned: tokyo.id,
        )!.id,
        nishinomiya.id,
      );
    });
  });

  group('remembersArea', () {
    test('not a guess before the first position', () {
      expect(remembersArea(tokyo, all, confirmed: false), isFalse);
      expect(remembersArea(tokyo, all, confirmed: true), isTrue);
    });

    test('the same area again only after a newer install', () {
      expect(
        remembersArea(
          tokyo,
          all,
          confirmed: true,
          last: tokyo.id,
          lastAt: DateTime.utc(2026, 12, 10),
        ),
        isFalse,
      );
      // Kushimoto used on day 1, Tokyo installed on day 3, the user still in
      // Kushimoto: remembered again, so a restart without a position keeps
      // Kushimoto.
      final lastAt = DateTime.utc(2026, 12, 1);
      expect(
        remembersArea(
          kushimoto,
          all,
          confirmed: true,
          last: kushimoto.id,
          lastAt: lastAt,
        ),
        isTrue,
      );
      expect(
        chooseMapArea(
          all,
          last: kushimoto.id,
          lastAt: DateTime.utc(2026, 12, 16),
        )!.id,
        kushimoto.id,
      );
    });
  });

  group('MapArea.installed', () {
    late Directory tmp;
    late SimpleKeyPair key;
    late TrustedKeys trust;

    setUpAll(() async {
      key = await Ed25519().newKeyPair();
      trust = TrustedKeys({
        'lychnion': [await publicKeyOf(key)],
      });
    });
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('lychnion-area');
    });
    tearDown(() => tmp.delete(recursive: true));

    /// Installs map [name] with a sites file whose meta has [bbox].
    Future<void> install(
      DownloadStore s,
      String name,
      List<double>? bbox,
    ) async {
      final dir = s.dirFor(ItemKind.map);
      await dir.create(recursive: true);
      // Named as lychnion-data names them: `<id>.<part>` (#115).
      final id = 'jp.map.$name';
      final sitesPath = '${dir.path}/$id.sites.sqlite';
      final db = sqlite3.open(sitesPath);
      db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
      if (bbox != null) {
        db.execute('INSERT INTO meta VALUES (?, ?)', [
          'bbox',
          jsonEncode(bbox),
        ]);
      }
      db.close();
      await File('${dir.path}/$id.pmtiles').writeAsBytes([1, 2, 3]);
      final files = [
        ('$id.pmtiles', 3, '0' * 64),
        ('$id.sites.sqlite', File(sitesPath).lengthSync(), '0' * 64),
      ];
      await s.markInstalled(
        CatalogItem.fromRecord(await signedRecord(key, id, 'map', files)),
      );
    }

    test('reads each box; the position chooses among them', () async {
      final s = DownloadStore(tmp, trust: trust);
      await install(s, 'kushimoto', kushimotoBox);
      await install(s, 'tokyo-central', tokyoBox);
      await install(s, 'nishinomiya', nishinomiyaBox);
      // The old choice: the id that sorts first.
      expect(s.mapPaths()!.pmtiles, endsWith('/jp.map.kushimoto.pmtiles'));

      final areas = MapArea.installed(s);
      expect(areas.map((a) => a.id), [
        'jp.map.kushimoto',
        'jp.map.nishinomiya',
        'jp.map.tokyo-central',
      ]);
      expect(areas.last.bbox, tokyoBox);
      expect(areas.last.title('en'), 'jp.map.tokyo-central');
      expect(
        chooseMapArea(areas, here: tokyoStation)!.paths.pmtiles,
        endsWith('/jp.map.tokyo-central.pmtiles'),
      );
      expect(
        chooseMapArea(areas, here: nishinomiyaStation)!.paths.sites,
        endsWith('/jp.map.nishinomiya.sites.sqlite'),
      );
    });

    test('an invalid box is ignored', () async {
      final s = DownloadStore(tmp, trust: trust);
      await install(s, 'inverted', [139.8, 35.73, 139.67, 35.62]);
      await install(s, 'short', [139.67, 35.62]);
      await install(s, 'outside', [139.67, 35.62, 190.0, 35.73]);
      expect(MapArea.installed(s).map((a) => a.bbox), [null, null, null]);
    });

    test('a box is read again when the sites file changes', () async {
      final s = DownloadStore(tmp, trust: trust);
      await install(s, 'a', tokyoBox);
      final path = MapArea.installed(s).single.paths.sites;
      expect(MapArea.readBbox(path), tokyoBox);
      final db = sqlite3.open(path);
      db.execute("UPDATE meta SET value = ? WHERE key = 'bbox'", [
        jsonEncode(nishinomiyaBox),
      ]);
      db.close();
      // A different modification time, even on coarse file systems.
      File(path).setLastModifiedSync(DateTime.utc(2030));
      expect(MapArea.readBbox(path), nishinomiyaBox);
    });

    test('a sites file without a box, or unreadable, has none', () async {
      final s = DownloadStore(tmp, trust: trust);
      await install(s, 'a', null);
      expect(MapArea.installed(s).single.bbox, isNull);
      expect(MapArea.readBbox('${tmp.path}/missing.sqlite'), isNull);
    });
  });

  group('AppSettings map area', () {
    late Directory tmp;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('lychnion-area-settings');
    });
    tearDown(() => tmp.delete(recursive: true));

    test('the chosen and the last area are kept', () async {
      final s = AppSettings();
      await s.load(dir: tmp);
      expect(s.mapPinned, isNull);
      expect(s.mapLast, isNull);
      await s.setMapPinned('jp.map.kushimoto');
      await s.setMapLast(
        'jp.map.tokyo-central',
        at: DateTime.utc(2026, 12, 16),
      );
      final again = AppSettings();
      await again.load(dir: tmp);
      expect(again.mapPinned, 'jp.map.kushimoto');
      expect(again.mapLast, 'jp.map.tokyo-central');
      expect(again.mapLastAt, DateTime.utc(2026, 12, 16));

      await again.setMapPinned(null);
      final third = AppSettings();
      await third.load(dir: tmp);
      expect(third.mapPinned, isNull);
    });
  });
}
