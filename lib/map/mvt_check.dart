import 'dart:math';
import 'dart:typed_data';

/// Checking a map tile (Mapbox Vector Tile, protobuf) before the map
/// decodes it (lychnion/lychnion#115).
///
/// Tiles come from PMTiles files that a publisher the user added can
/// sign. The decoder (flutter_map_vector_tiles) has no limits: a few bytes
/// per feature or value become objects of a hundred bytes or more. [checkMvt] walks the protobuf once,
/// without building objects, and throws a [FormatException] unless the
/// tile is well formed, within [MvtLimits], and every feature decodes the
/// way the renderer reads it.
abstract final class MvtLimits {
  // Measured on the real files of release 2026.12.0 (central Tokyo, the
  // densest area, 257 tiles, and its contours, 215 tiles) and on
  // Nishinomiya (917 tiles, and its contours, 847 tiles): see
  // test/pmtiles_hardening_test.dart. The count caps are 4 to 6 times
  // those numbers, so that a screen of crafted tiles (about 20, several
  // decoded at once) stays within a phone's memory: at the caps one tile
  // takes about 50 MB to decode. [maxPoints] and [maxLength] limit what
  // drawing it costs.

  /// Layers in one tile (real: at most 8).
  static const maxLayers = 64;

  /// Features in one tile, all layers together (real: at most 10,762).
  static const maxFeatures = 50000;

  /// Geometry integers in one tile (real: at most 254,756).
  static const maxGeometryInts = 1 << 20;

  /// Tag integers (key and value indexes) in one tile (real: at most
  /// 70,042).
  static const maxTagInts = 1 << 18;

  /// Keys plus values in one tile, all layers together (real: at most
  /// 5,932).
  static const maxKeysAndValues = 32768;

  /// Bytes in one layer name, key or string value (real: at most 238),
  /// and in all of them in one tile (real: at most 82,329). Labels are
  /// laid out on the UI thread.
  static const maxStringBytes = 4096;
  static const maxStringBytesPerTile = 1 << 20;

  /// Largest layer extent (real: 4096 for the map, 16384 for contours).
  static const maxExtent = 1 << 16;

  /// Coordinates may lie outside the tile (a buffer), at most this many
  /// extents from it (real: at most 0.5).
  static const maxOutside = 8;

  /// Points in one tile (real: at most 6,559). Each can become a label,
  /// placed on the UI thread.
  static const maxPoints = 30000;

  /// Length of all lines and polygon outlines in one tile, in extents
  /// (real: at most 386). A dashed line is cut into its dashes on the UI
  /// thread, by its length on the screen: without this cap, 5,000 long
  /// segments (20 kB) took 7 s and 2 GB to draw. Tiles that are shown
  /// enlarged may hold less, see [lengthAt]. This limits the work on the UI
  /// thread; turning the lines into an image can still take seconds.
  static const maxLength = 800.0;

  /// The closest zoom of the map.
  static const mapMaxZoom = 18;

  /// The most length for a tile at zoom [z] of a file that ends at
  /// [fileMaxZoom]. The map enlarges the tiles of the file's last zoom up
  /// to [mapMaxZoom]: a file that ends at 13 or later gets [maxLength]
  /// there, one that ends earlier half as much per zoom. So maps that end
  /// at 12 or below are not supported: real tiles there can be refused.
  ///
  /// Not covered: right after a jump to a closer zoom the map draws a tile
  /// it already has, enlarged, until the right one is read. Real tiles hold
  /// as much line at zoom 10 as at 15, so a cap cannot tell them apart; a
  /// crafted file can make the map stall for that moment.
  static double lengthAt(int z, int fileMaxZoom) => z < fileMaxZoom
      ? maxLength
      : min(maxLength, maxLength * pow(2.0, z - 13));
}

/// What a checked tile holds; the tests use it to measure real tiles.
class MvtStats {
  int layers = 0;
  int features = 0;
  int geometryInts = 0;
  int tagInts = 0;
  int keysAndValues = 0;
  int maxStringBytes = 0;
  int stringBytes = 0;
  int maxExtent = 0;

  /// How far the farthest coordinate is outside the tile, in extents.
  double outside = 0;

  /// Points of all point features together.
  int points = 0;

  /// Length of all lines and polygon rings together, in extents.
  double length = 0;
}

/// Checks the tile [b] as described in [MvtLimits]; throws a
/// [FormatException] if it is not a tile the map can draw safely.
/// [maxLength]: see [MvtLimits.lengthAt].
MvtStats checkMvt(Uint8List b, {double maxLength = MvtLimits.maxLength}) {
  final s = MvtStats();
  final r = _Pb(b, 0, b.length);
  while (!r.atEnd) {
    final (field, wire) = r.key();
    if (field != 3 || wire != 2) _bad('unexpected field $field in the tile');
    if (++s.layers > MvtLimits.maxLayers) _bad('too many layers');
    _layer(r.sub(), s);
    if (s.length > maxLength) _bad('lines too long');
  }
  return s;
}

Never _bad(String what) => throw FormatException('map tile: $what');

void _layer(_Pb r, MvtStats s) {
  var hasName = false, hasVersion = false;
  var keys = 0, values = 0, extent = 4096;
  // Key and value indexes are checked once the layer's keys and values are
  // all known: the encoder may write them after the features.
  var maxKey = -1, maxValue = -1;
  // The coordinates farthest from the tile, checked against the extent at
  // the end.
  final c = _Cursor();
  while (!r.atEnd) {
    final (field, wire) = r.key();
    switch ((field, wire)) {
      case (15, 0):
        if (hasVersion) _bad('two layer versions');
        hasVersion = true;
        final v = r.varint();
        if (v < 1 || v > 2) _bad('layer version $v');
      case (1, 2):
        if (hasName) _bad('two layer names');
        hasName = true;
        _string(r, s);
      case (2, 2):
        if (++s.features > MvtLimits.maxFeatures) _bad('too many features');
        final (k, v) = _feature(r.sub(), s, c);
        if (k > maxKey) maxKey = k;
        if (v > maxValue) maxValue = v;
      case (3, 2):
        keys++;
        if (++s.keysAndValues > MvtLimits.maxKeysAndValues) {
          _bad('too many keys');
        }
        _string(r, s);
      case (4, 2):
        values++;
        if (++s.keysAndValues > MvtLimits.maxKeysAndValues) {
          _bad('too many values');
        }
        _value(r.sub(), s);
      case (5, 0):
        extent = r.varint();
      default:
        _bad('unexpected field $field in a layer');
    }
  }
  if (!hasName || !hasVersion) _bad('a layer without a name or version');
  if (extent < 1 || extent > MvtLimits.maxExtent) _bad('extent $extent');
  if (extent > s.maxExtent) s.maxExtent = extent;
  if (maxKey >= keys || maxValue >= values) _bad('a tag names a missing key');
  final outside = max(-c.lo, c.hi - extent) / extent;
  if (outside > MvtLimits.maxOutside) _bad('coordinates far outside the tile');
  if (outside > s.outside) s.outside = outside;
  s.length += c.length / extent;
}

void _string(_Pb r, MvtStats s) {
  final n = r.sub().length;
  if (n > MvtLimits.maxStringBytes) _bad('a string of $n bytes');
  if (n > s.maxStringBytes) s.maxStringBytes = n;
  s.stringBytes += n;
  if (s.stringBytes > MvtLimits.maxStringBytesPerTile) _bad('too much text');
}

void _value(_Pb r, MvtStats s) {
  var has = false;
  while (!r.atEnd) {
    final (field, wire) = r.key();
    switch ((field, wire)) {
      case (1, 2):
        _string(r, s);
      case (2, 5):
        r.skip(4);
      case (3, 1):
        r.skip(8);
      case (4, 0) || (5, 0) || (6, 0) || (7, 0):
        r.varint();
      default:
        _bad('unexpected field $field in a value');
    }
    has = true;
  }
  // The decoder throws on a value without one.
  if (!has) _bad('an empty value');
}

/// Checks a feature, its coordinates with [c]; returns its largest key and
/// value indexes (-1: none).
(int, int) _feature(_Pb r, MvtStats s, _Cursor c) {
  var hasId = false, type = 0;
  _Pb? tags, geometry;
  var hasType = false;
  while (!r.atEnd) {
    final (field, wire) = r.key();
    switch ((field, wire)) {
      case (1, 0) when !hasId:
        hasId = true;
        r.varint();
      case (2, 2) when tags == null:
        tags = r.sub();
      case (3, 0) when !hasType:
        hasType = true;
        type = r.varint();
        // A varint over 32 bits reads as negative here, but the decoder
        // keeps only its low 32 bits: only 0 to 3 pass.
        if (type < 0 || type > 3) _bad('geometry type $type');
      case (4, 2) when geometry == null:
        geometry = r.sub();
      default:
        _bad('unexpected or repeated field $field in a feature');
    }
  }
  var maxKey = -1, maxValue = -1;
  if (tags != null) {
    var n = 0;
    while (!tags.atEnd) {
      final i = tags.uint32();
      if (n.isEven) {
        if (i > maxKey) maxKey = i;
      } else if (i > maxValue) {
        maxValue = i;
      }
      n++;
    }
    if (n.isOdd) _bad('an odd number of tags');
    s.tagInts += n;
    if (s.tagInts > MvtLimits.maxTagInts) _bad('too many tags');
  }
  final g = <int>[];
  if (geometry != null) {
    while (!geometry.atEnd) {
      g.add(geometry.uint32());
      if (s.geometryInts + g.length > MvtLimits.maxGeometryInts) {
        _bad('too much geometry');
      }
    }
  }
  s.geometryInts += g.length;
  switch (type) {
    case 1:
      _points(g, c);
      s.points += g.length ~/ 2;
      if (s.points > MvtLimits.maxPoints) _bad('too many points');
    case 2:
      _lines(g, c);
    case 3:
      _polygons(g, c);
    // 0: unknown, not drawn.
  }
  return (maxKey, maxValue);
}

// Geometry commands (https://github.com/mapbox/vector-tile-spec/tree/master/2.1#43-geometry-encoding),
// checked as flutter_map_vector_tiles' mvt_decoder.dart reads them.
const _moveTo = 1, _lineTo = 2, _closePath = 7;

int _zigZag(int v) => ((v >> 1) ^ -(v & 1)).toSigned(32);

/// The smallest and largest coordinate seen, and the length drawn.
class _Cursor {
  int lo = 0, hi = 0;
  double length = 0;

  /// A straight line over [dx] and [dy].
  void line(int dx, int dy) {
    final x = dx.toDouble(), y = dy.toDouble();
    length += sqrt(x * x + y * y);
  }

  void see(int x, int y) {
    if (x < lo) lo = x;
    if (y < lo) lo = y;
    if (x > hi) hi = x;
    if (y > hi) hi = y;
  }
}

/// One MoveTo with at least one point, and nothing after it. Each point is
/// relative to the one before.
void _points(List<int> g, _Cursor c) {
  if (g.isEmpty) _bad('a point without coordinates');
  final m = g[0];
  if (m & 7 != _moveTo || m >> 3 < 1) _bad('a point without MoveTo');
  if (g.length != 1 + 2 * (m >> 3)) _bad('point coordinates do not match');
  var x = 0, y = 0;
  for (var j = 1; j < g.length; j += 2) {
    x += _zigZag(g[j]);
    y += _zigZag(g[j + 1]);
    c.see(x, y);
  }
}

/// One or more lines: MoveTo(1) x y, LineTo(n ≥ 1) and 2n values. The
/// cursor is not reset between lines, as in the renderer.
void _lines(List<int> g, _Cursor c) {
  if (g.isEmpty) _bad('a line without coordinates');
  var i = 0, cx = 0, cy = 0;
  while (i < g.length) {
    final end = _ring(g, i, 'line');
    for (var j = i + 1; j < end; j += 2) {
      // Skip the LineTo command between the first point and the rest.
      if (j == i + 3) j++;
      final dx = _zigZag(g[j]), dy = _zigZag(g[j + 1]);
      if (j > i + 1) c.line(dx, dy);
      cx += dx;
      cy += dy;
      c.see(cx, cy);
    }
    i = end;
  }
}

/// Reads MoveTo(1) x y LineTo(n ≥ 1) and 2n values from [i]; returns
/// the index after them.
int _ring(List<int> g, int i, String what) {
  if (i + 4 > g.length || g[i] != (1 << 3 | _moveTo)) {
    _bad('a $what without MoveTo and LineTo');
  }
  final c = g[i + 3];
  final n = c >> 3;
  if (c & 7 != _lineTo || n < 1) _bad('a $what without LineTo');
  final end = i + 4 + 2 * n;
  if (end > g.length) _bad('$what coordinates cut off');
  return end;
}

/// One or more rings, each MoveTo(1) x y LineTo(n ≥ 1) 2n ClosePath(1).
void _polygons(List<int> g, _Cursor c) {
  if (g.isEmpty) _bad('a polygon without rings');
  // The cursor is not reset between rings, as in the renderer.
  var cx = 0, cy = 0, i = 0;
  while (i < g.length) {
    final start = i;
    final end = _ring(g, i, 'polygon ring');
    if (end >= g.length || g[end] != (1 << 3 | _closePath)) {
      _bad('a polygon ring without ClosePath');
    }
    cx += _zigZag(g[start + 1]);
    cy += _zigZag(g[start + 2]);
    c.see(cx, cy);
    final x0 = cx, y0 = cy;
    for (var j = start + 4; j < end; j += 2) {
      final dx = _zigZag(g[j]), dy = _zigZag(g[j + 1]);
      c.line(dx, dy);
      cx += dx;
      cy += dy;
      c.see(cx, cy);
    }
    c.line(x0 - cx, y0 - cy);
    i = end + 1;
  }
}

/// A protobuf reader over [b] from [pos] to [end] that only checks.
class _Pb {
  _Pb(this.b, this.pos, this.end);

  final Uint8List b;
  int pos;
  final int end;

  bool get atEnd => pos >= end;
  int get length => end - pos;

  /// A varint of at most 64 bits.
  int varint() {
    var v = 0;
    for (var shift = 0; shift < 64; shift += 7) {
      if (pos >= end) _bad('cut off');
      final x = b[pos++];
      v |= (x & 0x7f) << shift;
      if (x < 0x80) return v;
    }
    _bad('a varint longer than 10 bytes');
  }

  int uint32() {
    final v = varint();
    if (v < 0 || v > 0xffffffff) _bad('a value over 32 bits');
    return v;
  }

  (int, int) key() {
    final k = varint();
    if (k < 8 || k > 0x7fffffff) _bad('field key $k');
    return (k >> 3, k & 7);
  }

  /// A length-delimited part; [pos] moves past it.
  _Pb sub() {
    final n = varint();
    if (n < 0 || n > end - pos) _bad('a part longer than the tile');
    final p = _Pb(b, pos, pos + n);
    pos += n;
    return p;
  }

  void skip(int n) {
    if (n > end - pos) _bad('cut off');
    pos += n;
  }
}
