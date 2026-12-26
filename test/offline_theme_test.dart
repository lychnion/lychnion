import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/map/offline_theme.dart';

void main() {
  Theme read(String lang, {bool contours = false}) =>
      offlineLightTheme(lang: lang, contours: contours);
  List<String> ids(bool contours) =>
      read('ja', contours: contours).layers.map((l) => l.id).toList();

  test('the renderer understands every layer of the theme', () {
    final warnings = <String>[];
    final theme = offlineLightTheme(
      lang: 'ja',
      contours: true,
      logger: Logger.custom(onWarn: warnings.add),
    );
    expect(warnings, isEmpty);
    // The theme's 70 layers and 4 for the contours.
    expect(theme.layers, hasLength(74));
  });

  test('the theme id names the language and the contours', () {
    // Finished tiles are kept in memory by theme id: none may be shared.
    expect({
      for (final lang in ['en', 'ja'])
        for (final contours in [false, true]) read(lang, contours: contours).id,
    }, hasLength(4));
  });

  test('labels are in the wanted language, else in the local name', () {
    String? label(String lang, Map<String, Object?> names) {
      final layer = read(lang).layers
          .whereType<SymbolThemeLayer>()
          .firstWhere((l) => l.id == 'places_locality');
      return layer.textField.eval(EvalContext(zoom: 12, properties: names));
    }

    const names = {'name': '西宮市', 'name:en': 'Nishinomiya'};
    expect(label('en', names), 'Nishinomiya');
    expect(label('ja', names), '西宮市');
    expect(label('en', {'name': '西宮市'}), '西宮市');
  });

  test('without contours the theme has no contour layers', () {
    expect(ids(false).where((id) => id.startsWith('contours')), isEmpty);
  });

  test('contour lines go under the roads, labels under the other labels', () {
    final plain = ids(false), withC = ids(true);
    expect(withC.length, plain.length + 4);
    expect(withC.where((id) => !id.startsWith('contours')), plain);
    final roads = withC.indexOf('roads_tunnels_other_casing');
    for (final id in ['contours_low', 'contours_minor', 'contours_index']) {
      expect(withC.indexOf(id), lessThan(roads), reason: id);
    }
    final firstOtherSymbol = read('ja', contours: true).layers.indexWhere(
      (l) => l is SymbolThemeLayer && l.id != 'contours_label',
    );
    expect(withC.indexOf('contours_label'), lessThan(firstOtherSymbol));
  });

  test('contour lines are drawn at every zoom from 11', () {
    final layers = read('ja', contours: true).layers.where(
      (l) => l.id.startsWith('contours') && l is! SymbolThemeLayer,
    );
    for (var z = 11; z <= 18; z++) {
      expect(
        layers.where((l) => l.coversZoom(z.toDouble())),
        isNotEmpty,
        reason: 'zoom $z',
      );
    }
  });
}
