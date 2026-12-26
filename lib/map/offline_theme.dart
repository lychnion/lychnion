import 'package:flutter/foundation.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart';

import 'protomaps_light.dart';

/// The Protomaps light theme made to work offline ([protomapsLight]).
///
/// - Labels: a plain name lookup in the wanted language, falling back to
///   the local name, in the system font.
/// - No icons: the theme loads sprites from the internet.
/// - No minor-road labels: in Japan these are mostly municipal road numbers
///   (西1276 …), too noisy.
///
/// [logger] gets style problems; by default only with `MAP_THEME_LOG`.
Theme offlineLightTheme({
  required String lang,
  bool contours = false,
  Logger logger = const Logger.custom(onWarn: _log),
}) {
  final nameField = [
    'coalesce',
    ['get', 'name:$lang'],
    ['get', 'name'],
  ];
  final layers = <Map<String, Object>>[];
  var linesAdded = false, labelsAdded = false;
  for (final layer in protomapsLight) {
    final copy = Map<String, Object>.from(layer);
    final layout = layer['layout'];
    if (layout is Map && layout.containsKey('text-field')) {
      copy['layout'] = <String, Object>{
        ...layout.cast<String, Object>(),
        'text-field': nameField,
      };
    }
    // GSI contours (source "contours", layer Cntr): lines under the roads,
    // height labels under the other labels.
    if (contours && layer['id'] == 'roads_tunnels_other_casing') {
      layers.addAll(_contourLines);
      linesAdded = true;
    }
    if (contours && !labelsAdded && layer['type'] == 'symbol') {
      layers.add(_contourLabels);
      labelsAdded = true;
    }
    layers.add(copy);
  }
  if (contours && !labelsAdded) layers.add(_contourLabels);
  assert(
    !contours || linesAdded,
    'roads_tunnels_other_casing is gone from the Protomaps theme: '
    'choose another layer to put the contour lines under',
  );
  return ThemeReader(logger: logger).read({
    'version': 8,
    'layers': layers,
  }, id: 'lychnion-$lang${contours ? '-contours' : ''}');
}

void _log(String message) {
  if (const bool.fromEnvironment('MAP_THEME_LOG')) debugPrint(message);
}

// Contour lines from the GSI optimal vector tiles (layer Cntr, height in
// vt_alti). The tiles hold 100 m lines up to z13 and 10 m lines from z14.
// Drawn: all lines at z11-13, 50 m index lines from z14, all lines from z15.
// maxzoom is exclusive, as in the MapLibre style spec.
final _index = [
  'match',
  ['get', 'vt_alti'],
  [for (var h = -500; h <= 4000; h += 50) h],
  true,
  false,
];
Map<String, Object> _contourLine(
  String id,
  int minzoom,
  int maxzoom,
  Object? filter,
  String color,
  double width,
) => {
  'id': id,
  'type': 'line',
  'source': 'contours',
  'source-layer': 'Cntr',
  'minzoom': minzoom,
  'maxzoom': maxzoom,
  'filter': ?filter,
  'paint': {'line-color': color, 'line-width': width, 'line-opacity': 0.85},
};
final _contourLines = <Map<String, Object>>[
  // z11-13: the tiles only hold 100 m lines.
  _contourLine('contours_low', 11, 14, null, '#a0724a', 0.8),
  _contourLine('contours_minor', 15, 24, ['!', _index], '#c8a07a', 0.6),
  _contourLine('contours_index', 14, 24, _index, '#a0724a', 1.0),
];
final _contourLabels = <String, Object>{
  'id': 'contours_label',
  'type': 'symbol',
  'source': 'contours',
  'source-layer': 'Cntr',
  'minzoom': 14,
  'filter': _index,
  'layout': {
    'symbol-placement': 'line',
    'text-field': [
      'to-string',
      ['get', 'vt_alti'],
    ],
    'text-size': 10,
  },
  'paint': {
    'text-color': '#8a5a32',
    'text-halo-color': '#ffffff',
    'text-halo-width': 1.5,
  },
};
