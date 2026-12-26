import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/app/text_delegates.dart';
import 'package:lychnion/map/evac_sites.dart';
import 'package:lychnion/map/map_screen.dart';
import 'package:lychnion/map/map_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';

const fixture = 'test/support/contours-tiny.pmtiles';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('map_screen_test');
    File(fixture).copySync('${tmp.path}/area.pmtiles');
    File(fixture).copySync('${tmp.path}/area.contours.pmtiles');
    sqlite3.open('${tmp.path}/area.inundation.mbtiles')
      ..execute(
        'CREATE TABLE tiles(zoom_level INTEGER, tile_column INTEGER, '
        'tile_row INTEGER, tile_data BLOB)',
      )
      ..close();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<MapState> load(WidgetTester tester) async {
    final s = MapState(
      pmtilesPath: '${tmp.path}/area.pmtiles',
      sitesAsset: 'unused',
      sitesPath: 'assets/maps/jp.map.nishinomiya.sites.sqlite',
      mockLocation: '34.7376,135.3417',
    );
    await tester.runAsync(s.load);
    expect(s.error, isNull);
    expect(s.contourTiles, isNotNull);
    expect(s.inundationTiles, isNotNull);
    return s;
  }

  Future<void> show(
    WidgetTester tester,
    MapState s, {
    String lang = 'ja',
    bool contours = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        localizationsDelegates: appTextDelegates,
        supportedLocales: const [Locale('en'), Locale('ja')],
        home: Scaffold(
          body: MapScreen(state: s, showContours: contours),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Removes the map and lets its timers end.
  Future<void> close(WidgetTester tester, MapState s) async {
    await tester.pumpWidget(const SizedBox());
    s.dispose();
    await tester.pump(const Duration(seconds: 5));
  }

  vt.VectorTileLayer layer(WidgetTester tester) =>
      tester.widget(find.byType(vt.VectorTileLayer));

  testWidgets('tsunami areas show again after another hazard', (tester) async {
    final s = await load(tester);
    await show(tester, s);
    for (final h in [Hazard.tsunami, Hazard.flood, Hazard.tsunami]) {
      s.selectHazard(h);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: h.name);
      expect(
        find.byType(TileLayer),
        h == Hazard.tsunami ? findsOneWidget : findsNothing,
      );
    }
    // The old area's state goes before its screen does.
    s.inundationTiles!.close();
    s.selectHazard(Hazard.flood);
    await tester.pump(const Duration(milliseconds: 100));
    s.selectHazard(Hazard.tsunami);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    await close(tester, s);
  });

  testWidgets('the layer keeps its theme and tiles until they change', (
    tester,
  ) async {
    final s = await load(tester);
    await show(tester, s);
    final first = layer(tester);
    expect(first.tileProviders.providers.keys, ['protomaps', 'contours']);
    await show(tester, s);
    expect(layer(tester).theme, same(first.theme));
    expect(layer(tester).tileProviders, same(first.tileProviders));

    await show(tester, s, contours: false);
    expect(layer(tester).tileProviders.providers.keys, ['protomaps']);
    expect(layer(tester).theme.id, 'lychnion-ja');
    await show(tester, s, lang: 'en');
    expect(layer(tester).theme.id, 'lychnion-en-contours');
    expect(tester.takeException(), isNull);
    await close(tester, s);
  });

  testWidgets('no map images go to disk', (tester) async {
    final s = await load(tester);
    await show(tester, s);
    expect(layer(tester).diskCacheMaximumSizeInBytes, 0);
    expect(
      layer(tester).tileProviders.providers.values
          .map((p) => p.cacheBytesToDisk),
      everyElement(isFalse),
    );
    await close(tester, s);
  });

  testWidgets('the map copes with memory pressure', (tester) async {
    final s = await load(tester);
    await show(tester, s);
    tester.binding.handleMemoryPressure();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.byType(vt.VectorTileLayer), findsOneWidget);
    await close(tester, s);
    expect(tester.takeException(), isNull);
  });
}
