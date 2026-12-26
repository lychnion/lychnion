import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lychnion/map/map_state.dart';
import 'package:lychnion/map/tile_cache.dart';

void main() {
  test(
    'the map images of earlier versions are deleted, nothing else',
    () async {
      final root = await Directory.systemTemp.createTemp('tile_cache_test');
      addTearDown(() => root.delete(recursive: true));
      Future<Directory> folder(String path) async {
        await File('${root.path}/$path/m/0_0_0.png').create(recursive: true);
        return Directory('${root.path}/$path');
      }

      final old = [
        await folder('cache/map-tiles'),
        await folder('temp/lychnion-map-tiles'),
      ];
      final shared = await folder('temp/.vector_map');
      final others = [await folder('cache/other'), await folder('temp/other')];
      Future<void> delete({required bool tempIsOurs}) => OldTileCaches.deleteIn(
        cache: Directory('${root.path}/cache'),
        temp: Directory('${root.path}/temp'),
        tempIsOurs: tempIsOurs,
      );

      await delete(tempIsOurs: false);
      expect(old.where((d) => d.existsSync()), isEmpty);
      expect(shared.existsSync(), isTrue);
      await delete(tempIsOurs: true); // the others are gone already
      expect(shared.existsSync(), isFalse);
      expect(others.where((d) => !d.existsSync()), isEmpty);
    },
  );

  group('MapState', () {
    const fixture = 'test/support/contours-tiny.pmtiles';
    const sites = 'assets/maps/jp.map.nishinomiya.sites.sqlite';

    MapState state() => MapState(
      pmtilesPath: fixture,
      sitesAsset: '',
      sitesPath: sites,
      mockLocation: '34.7376,135.3417',
    );

    test('a load opens the map file and finds the position', () async {
      final s = state();
      addTearDown(s.dispose);
      await s.load();
      expect(s.error, isNull);
      expect(s.tiles, isNotNull);
      expect(s.here, isNotNull);
    });

    test('a load that ends after dispose leaves the state alone', () async {
      final s = state();
      var notified = 0;
      s.addListener(() => notified++);
      final loading = s.load();
      s.dispose(); // while the map file is still being opened
      await loading;
      expect(notified, 0);
      expect(s.tiles, isNull);
      expect(s.here, isNull);
    });

    test('a failed load after dispose stays quiet', () async {
      final s = MapState(pmtilesPath: '/nonexistent.pmtiles', sitesAsset: '');
      final loading = s.load();
      s.dispose();
      await loading; // must not throw on the disposed notifier
      expect(s.error, isNull);
    });
  });

  group('location permission', () {
    tearDown(() => MapState.askSystem = Geolocator.requestPermission);

    test('states asking at once share one dialog', () async {
      var asked = 0;
      final answer = Completer<LocationPermission>();
      MapState.askSystem = () {
        asked++;
        return answer.future;
      };
      final a = MapState.requestPermission();
      final b = MapState.requestPermission();
      answer.complete(LocationPermission.whileInUse);
      expect(await a, LocationPermission.whileInUse);
      expect(await b, LocationPermission.whileInUse);
      expect(asked, 1);
      // Answered: the next request asks again.
      await MapState.requestPermission();
      expect(asked, 2);
    });

    test('a failed request is not kept', () async {
      var asked = 0;
      MapState.askSystem = () async {
        asked++;
        if (asked == 1) throw StateError('dialog failed');
        return LocationPermission.denied;
      };
      await expectLater(MapState.requestPermission(), throwsStateError);
      expect(await MapState.requestPermission(), LocationPermission.denied);
      expect(asked, 2);
    });
  });
}
