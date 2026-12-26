// Crafted and truncated map and contour files (PMTiles) and map tiles
// (lychnion/lychnion#115, part 2): any publisher the user added can ship
// one. Each must be refused with a FormatException (never a range error,
// an unbounded gunzip or a huge allocation), and the real files must still
// open.
//
// Measuring real files: flutter test test/pmtiles_hardening_test.dart
//   --plain-name 'real files' --dart-define=PMTILES_REAL_DIR=/folder
// reads every tile of every .pmtiles file in the folder and prints the
// largest values next to the caps.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart'
    hide PmTilesHeader;
// What the map does with a tile is not exported.
// ignore_for_file: implementation_imports
import 'package:flutter_map_vector_tiles/src/mvt/mvt_decoder.dart';
import 'package:flutter_map_vector_tiles/src/pipeline/tile_processor.dart';
import 'package:flutter_map_vector_tiles/src/render/display_tile_data.dart';
import 'package:flutter_map_vector_tiles/src/render/symbol_layouter.dart';
import 'package:flutter_map_vector_tiles/src/render/tile_rasterizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/map/map_state.dart';
import 'package:lychnion/map/mvt_check.dart';
import 'package:lychnion/map/offline_theme.dart';
import 'package:lychnion/map/safe_pmtiles.dart';

const fixture = 'test/support/contours-tiny.pmtiles';
const sitesPath = 'assets/maps/jp.map.nishinomiya.sites.sqlite';

final throwsFormat = throwsA(isA<FormatException>());

/// Without the background, which would be drawn for an empty tile too.
final _theme = () {
  final t = offlineLightTheme(lang: 'en', contours: true);
  return Theme(
    id: t.id,
    layers: [
      for (final l in t.layers)
        if (l.sourceLayer != null) l,
    ],
  );
}();

/// Decodes a tile of zoom [dataZoom] (else [zoom]) and draws its first
/// display tile at [zoom] as the map does, labels included, with the
/// layers of both map sources. Returns whether a shape was drawn.
bool drawAll(Uint8List b, {double zoom = 14, int? dataZoom}) {
  final z = dataZoom ?? zoom.toInt();
  final tile = prepareTileSync(
    PrepareInput(
      z: z,
      x: 0,
      y: 0,
      bytes: b,
      layerProperties: {for (final l in _theme.layers) ?l.sourceLayer: null},
    ),
  );
  final data = DisplayTileData(
    displayKey: TileKey(zoom.toInt(), 0, 0),
    sources: {'protomaps': tile, 'contours': tile},
  );
  final picture = TileRasterizer.record(
    theme: _theme,
    data: data,
    styleZoom: zoom,
    devicePixelRatio: 3,
  );
  picture?.dispose();
  SymbolLayouter.layout(theme: _theme, data: data, styleZoom: zoom);
  return picture != null;
}

late Directory tmp;
var _n = 0;

/// A new file path in the test's temporary folder.
String newPath() => '${tmp.path}/f${_n++}.pmtiles';

String write(List<int> b) {
  final p = newPath();
  File(p).writeAsBytesSync(b);
  return p;
}

// --- Protobuf and PMTiles encoding for crafted files ---

List<int> varint(int v) {
  final out = <int>[];
  while (v >= 0x80 || v < 0) {
    out.add((v & 0x7f) | 0x80);
    v = v >>> 7;
  }
  out.add(v);
  return out;
}

List<int> field(int f, int wire) => varint(f << 3 | wire);
List<int> lenField(int f, List<int> b) => [
  ...field(f, 2),
  ...varint(b.length),
  ...b,
];
List<int> varField(int f, int v) => [...field(f, 0), ...varint(v)];
List<int> packed(int f, List<int> values) =>
    lenField(f, [for (final v in values) ...varint(v)]);
int zz(int v) => (v << 1) ^ (v >> 31);
int cmd(int id, int count) => count << 3 | id;

/// A feature of [type] with [geometry] and [tags].
List<int> feature(
  int type,
  List<int> geometry, {
  List<int> tags = const [0, 0],
  int id = 1,
}) => [
  ...varField(1, id),
  ...packed(2, tags),
  ...varField(3, type),
  ...packed(4, geometry),
];

final pointGeom = [cmd(1, 1), zz(10), zz(20)];
final lineGeom = [
  cmd(1, 1),
  zz(0),
  zz(0),
  cmd(2, 2),
  zz(100),
  zz(0),
  zz(0),
  zz(100),
];
// A square, clockwise in tile coordinates (y down): positive area.
final squareGeom = [
  cmd(1, 1), zz(0), zz(0), //
  cmd(2, 3), zz(100), zz(0), zz(0), zz(100), zz(-100), zz(0),
  cmd(7, 1),
];

/// A layer named [name] with [features], one key and one value.
List<int> layer(
  List<List<int>> features, {
  String name = 'roads',
  List<List<int>>? keys,
  List<List<int>>? values,
  int extent = 4096,
  int version = 2,
}) => [
  ...varField(15, version),
  ...lenField(1, name.codeUnits),
  for (final f in features) ...lenField(2, f),
  for (final k in keys ?? ['kind'.codeUnits]) ...lenField(3, k),
  for (final v in values ?? [lenField(1, 'rail'.codeUnits)]) ...lenField(4, v),
  ...varField(5, extent),
];

List<int> tileOf(List<List<int>> layers) => [
  for (final l in layers) ...lenField(3, l),
];

Uint8List goodTile() => Uint8List.fromList(
  tileOf([
    layer([
      feature(1, pointGeom),
      feature(2, lineGeom),
      feature(3, squareGeom),
    ]),
  ]),
);

/// A directory entry: tile id, run length (0: leaf), offset, length.
typedef E = (int id, int run, int offset, int length);

/// A directory as stored (before compression).
List<int> directory(List<E> entries, {bool zeroOffsets = true}) {
  final out = <int>[...varint(entries.length)];
  var last = 0;
  for (final e in entries) {
    out.addAll(varint(e.$1 - last));
    last = e.$1;
  }
  for (final e in entries) {
    out.addAll(varint(e.$2));
  }
  for (final e in entries) {
    out.addAll(varint(e.$4));
  }
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    final follows =
        zeroOffsets && i > 0 && entries[i - 1].$3 + entries[i - 1].$4 == e.$3;
    out.addAll(varint(follows ? 0 : e.$3 + 1));
  }
  return out;
}

List<int> gz(List<int> b) => gzip.encode(b);

/// A PMTiles v3 file. [tiles]: id → MVT bytes. [root] and [leaves]
/// replace the directories built from [tiles] (leaves as stored, already
/// compressed with [internal]). Header fields can be changed afterwards
/// with [patch].
Uint8List pmtiles({
  Map<int, List<int>>? tiles,
  List<int>? root,
  List<int> leaves = const [],
  List<int>? metadata,
  int internal = 2,
  int tileComp = 2,
  int minZoom = 0,
  int maxZoom = 14,
}) {
  tiles ??= {0: goodTile(), 1: goodTile()};
  final data = <int>[];
  final entries = <E>[];
  for (final id in tiles.keys.toList()..sort()) {
    final t = tileComp == 2 ? gz(tiles[id]!) : tiles[id]!;
    entries.add((id, 1, data.length, t.length));
    data.addAll(t);
  }
  List<int> pack(List<int> b) => internal == 2 ? gz(b) : b;
  final r = root ?? pack(directory(entries));
  final meta = metadata ?? pack('{"name":"t"}'.codeUnits);
  const h = PmTilesHeader.length;
  final b = BytesBuilder()
    ..add(Uint8List(h))
    ..add(r)
    ..add(meta)
    ..add(leaves)
    ..add(data);
  final out = b.takeBytes();
  final d = ByteData.sublistView(out);
  out.setRange(0, 7, 'PMTiles'.codeUnits);
  out[7] = 3;
  void u64(int at, int v) => d.setUint64(at, v, Endian.little);
  u64(0x08, h);
  u64(0x10, r.length);
  u64(0x18, h + r.length);
  u64(0x20, meta.length);
  u64(0x28, h + r.length + meta.length);
  u64(0x30, leaves.length);
  u64(0x38, h + r.length + meta.length + leaves.length);
  u64(0x40, data.length);
  u64(0x48, tiles.length);
  u64(0x50, entries.length);
  u64(0x58, tiles.length);
  out[0x60] = 1;
  out[0x61] = internal;
  out[0x62] = tileComp;
  out[0x63] = 1;
  out[0x64] = minZoom;
  out[0x65] = maxZoom;
  void e7(int at, double v) => d.setInt32(at, (v * 1e7).round(), Endian.little);
  e7(0x66, 139.6);
  e7(0x6a, 35.6);
  e7(0x6e, 139.8);
  e7(0x72, 35.8);
  out[0x76] = 0;
  e7(0x77, 139.7);
  e7(0x7b, 35.7);
  return out;
}

/// [b] with header bytes changed by [f].
Uint8List patch(Uint8List b, void Function(ByteData d) f) {
  final c = Uint8List.fromList(b);
  f(ByteData.sublistView(c));
  return c;
}

void u64(ByteData d, int at, int v) => d.setUint64(at, v, Endian.little);

Future<void> expectRefused(List<int> file) async {
  await expectLater(SafePmTiles.open(write(file)), throwsFormat);
}

/// Opens [file] (which must open) and expects reading tile z/x/y to fail.
Future<void> expectTileRefused(List<int> file, int z, int x, int y) async {
  final p = await SafePmTiles.open(write(file));
  await expectLater(p.tile(z, x, y), throwsFormat);
}

void main() {
  setUpAll(() => tmp = Directory.systemTemp.createTempSync('fk_115_pm'));
  tearDownAll(() => tmp.deleteSync(recursive: true));

  group('tile ids', () {
    test('match the PMTiles spec', () {
      expect(tileId(0, 0, 0), 0);
      expect(tileId(1, 0, 0), 1);
      expect(tileId(1, 0, 1), 2);
      expect(tileId(1, 1, 1), 3);
      expect(tileId(1, 1, 0), 4);
      expect(tileId(2, 0, 0), 5);
      expect(tileId(12, 3423, 1763), 19078479);
      expect(lastTileId(0), 0);
      expect(lastTileId(1), 4);
    });
  });

  group('header', () {
    test('a file made here opens and its tiles read', () async {
      final p = await SafePmTiles.open(write(pmtiles()));
      expect(await p.tile(0, 0, 0), goodTile());
      expect(await p.tile(1, 0, 0), goodTile());
      expect(await p.tile(1, 1, 1), isNull);
      expect(await p.tile(15, 0, 0), isNull, reason: 'above max zoom');
      expect(await p.tile(1, 2, 0), isNull, reason: 'x out of range');
      expect((await p.metadata())['name'], 't');
    });

    test('uncompressed directories and tiles are read', () async {
      final p = await SafePmTiles.open(
        write(pmtiles(internal: 1, tileComp: 1)),
      );
      expect(await p.tile(0, 0, 0), goodTile());
    });

    test('every truncation is refused', () async {
      final full = pmtiles();
      for (var cut = 0; cut < full.length; cut++) {
        await expectLater(
          SafePmTiles.open(write(Uint8List.sublistView(full, 0, cut))),
          throwsFormat,
          reason: 'cut at $cut of ${full.length}',
        );
      }
    });

    test('other files, versions and magic are refused', () async {
      await expectRefused([]);
      await expectRefused(List.filled(200, 0));
      await expectRefused(
        'SQLite format 3\x00'.codeUnits + List.filled(200, 0),
      );
      await expectRefused(patch(pmtiles(), (d) => d.setUint8(7, 2)));
      await expectRefused(patch(pmtiles(), (d) => d.setUint8(0, 0x70)));
    });

    test('offsets and lengths outside the file are refused', () async {
      final good = pmtiles();
      for (var at = 0x08; at <= 0x40; at += 8) {
        for (final v in [0, 5, good.length + 1, 1 << 62, -1, -(1 << 62)]) {
          // A zero length is allowed for metadata and leaf directories.
          if (v == 0 && (at == 0x20 || at == 0x30 || at == 0x40)) continue;
          // A short leaf section is still inside the file.
          if (v == 5 && at == 0x30) continue;
          // The leaf section is empty: its offset may be anything in the
          // file.
          if (at == 0x28 && (v == 0 || v == 5)) continue;
          await expectLater(
            SafePmTiles.open(write(patch(good, (d) => u64(d, at, v)))),
            throwsFormat,
            reason: 'field 0x${at.toRadixString(16)} = $v',
          );
        }
      }
    });

    test('an empty section may have any offset in the file', () async {
      final good = pmtiles();
      for (final at in [0, good.length]) {
        final p = await SafePmTiles.open(
          write(patch(good, (d) => u64(d, 0x28, at))),
        );
        expect(await p.tile(0, 0, 0), goodTile());
      }
      await expectRefused(patch(good, (d) => u64(d, 0x28, good.length + 1)));
      // An entry into an empty section is still refused.
      await expectRefused(pmtiles(root: gz(directory([(0, 0, 0, 10)]))));
    });

    test('a root directory past the first 16 KiB is refused', () async {
      final good = pmtiles();
      final big = Uint8List(20000)..setRange(0, good.length, good);
      await expectRefused(patch(big, (d) => u64(d, 0x08, 16380)));
    });

    test('metadata over the cap is refused', () async {
      final good = pmtiles();
      // Sparse: the metadata claims 1 MiB + 1 past the tile data.
      final path = write(good);
      final f = File(path).openSync(mode: FileMode.append)
        ..truncateSync(good.length + PmTilesLimits.maxMetadataBytes + 2)
        ..closeSync();
      expect(f, isNotNull);
      final b = File(path).readAsBytesSync();
      await expectRefused(
        patch(b, (d) {
          u64(d, 0x18, good.length);
          u64(d, 0x20, PmTilesLimits.maxMetadataBytes + 1);
        }),
      );
    });

    test('a metadata gzip bomb is refused', () async {
      await expectRefused(
        pmtiles(
          metadata: gz(Uint8List(PmTilesLimits.maxMetadataJsonBytes + 1)),
        ),
      );
    });

    test('metadata that is not a JSON object is refused', () async {
      await expectRefused(pmtiles(metadata: gz('[1]'.codeUnits)));
      await expectRefused(pmtiles(metadata: gz('{"a":'.codeUnits)));
      await expectRefused(pmtiles(metadata: gz([0xff, 0xfe])));
      await expectRefused(pmtiles(metadata: '{"a":1}'.codeUnits));
    });

    test('compressions other than none and gzip are refused', () async {
      for (final c in [0, 3, 4, 5, 255]) {
        await expectRefused(patch(pmtiles(), (d) => d.setUint8(0x61, c)));
        await expectRefused(patch(pmtiles(), (d) => d.setUint8(0x62, c)));
      }
    });

    test('tile types other than vector tiles are refused', () async {
      for (final t in [0, 2, 3, 4, 5, 6]) {
        await expectRefused(patch(pmtiles(), (d) => d.setUint8(0x63, t)));
      }
    });

    test('bad zoom levels and bounds are refused', () async {
      await expectRefused(pmtiles(minZoom: 5, maxZoom: 4));
      await expectRefused(pmtiles(maxZoom: PmTilesLimits.maxZoom + 1));
      void e7(ByteData d, int at, double v) =>
          d.setInt32(at, (v * 1e7).round(), Endian.little);
      for (final (at, v) in [
        (0x66, -181.0),
        (0x6a, 91.0),
        (0x6e, 200.0),
        (0x72, -95.0),
        (0x66, 139.9), // min lon above max lon
        (0x6a, 35.9), // min lat above max lat
        (0x77, 214.0),
        (0x7b, -91.0),
      ]) {
        await expectRefused(patch(pmtiles(), (d) => e7(d, at, v)));
      }
    });
  });

  group('directories', () {
    final t = gz(goodTile());
    Uint8List withRoot(List<int> dir, {List<int> leaves = const []}) =>
        pmtiles(root: gz(dir), leaves: leaves);

    test('crafted root directories are refused', () async {
      final len = t.length;
      for (final (why, dir) in <(String, List<int>)>[
        ('no entries claimed huge', varint(1 << 40)),
        ('more entries than bytes', [...varint(1000), 0, 0, 0]),
        ('ids not ascending', directory([(3, 1, 0, len), (3, 1, 0, len)])),
        ('id above max zoom', directory([(lastTileId(14) + 1, 1, 0, len)])),
        ('length 0', directory([(0, 1, 0, 0)])),
        ('first offset 0', [1, 0, 1, ...varint(len), 0]),
        ('outside tile data', directory([(0, 1, 1 << 20, len)])),
        (
          'tile over the cap',
          directory([(0, 1, 0, PmTilesLimits.maxTileBytes + 1)]),
        ),
        ('run overlaps next', directory([(0, 3, 0, len), (2, 1, 0, len)])),
        ('run past max zoom', directory([(lastTileId(14), 2, 0, len)])),
        ('leaf outside leaves', directory([(0, 0, 0, 10)])),
        (
          'leaf over the cap',
          directory([(0, 0, 0, PmTilesLimits.maxLeafBytes + 1)]),
        ),
        (
          'trailing data',
          [
            ...directory([(0, 1, 0, len)]),
            0,
          ],
        ),
        ('cut off', directory([(0, 1, 0, len)]).sublist(0, 3)),
        ('varint over 53 bits', [1, ...varint(1 << 54), 1, 1, 1]),
        ('run over 32 bits', [1, 0, ...varint(1 << 33), 1, 1]),
        ('length 2^32 - 1', directory([(0, 1, 0, 0xffffffff)])),
        ('endless varint', [1, ...List.filled(12, 0x80)]),
      ]) {
        await expectLater(
          SafePmTiles.open(write(withRoot(dir))),
          throwsFormat,
          reason: why,
        );
      }
    });

    test('a gzip bomb in the root directory is refused', () async {
      // 16 MiB of zeros packs into about 16 KiB; keep it inside the root.
      final bomb = GZipCodec(level: 9)
          .encode(Uint8List(PmTilesLimits.maxDirectoryBytes + 1));
      expect(bomb.length, lessThan(16000));
      await expectRefused(pmtiles(root: bomb));
    });

    test('leaf directories are followed; a loop is refused', () async {
      // Tile 0 in a leaf at the start of the leaf section.
      final leaf = gz(directory([(0, 1, 0, t.length)]));
      final ok = pmtiles(
        tiles: {0: goodTile()},
        root: gz(directory([(0, 0, 0, leaf.length)])),
        leaves: leaf,
      );
      final p = await SafePmTiles.open(write(ok));
      expect(await p.tile(0, 0, 0), goodTile());

      // A leaf that points at itself (uncompressed: its size is known).
      final self = directory([(0, 0, 0, 5)], zeroOffsets: false);
      expect(self.length, 5);
      await expectTileRefused(
        pmtiles(
          internal: 1,
          root: directory([(0, 0, 0, 5)], zeroOffsets: false),
          leaves: self,
        ),
        0,
        0,
        0,
      );
    });

    test('a gzip bomb in a leaf directory is refused', () async {
      final bomb = GZipCodec(level: 9)
          .encode(Uint8List(PmTilesLimits.maxDirectoryBytes + 1));
      await expectTileRefused(
        pmtiles(root: gz(directory([(0, 0, 0, bomb.length)])), leaves: bomb),
        0,
        0,
        0,
      );
    });

    test('more leaves than the cache holds read right, also at once', () async {
      // Tiles 0–11, each in its own leaf.
      const n = 12;
      final leaves = <int>[];
      final rootEntries = <E>[];
      final tiles = <int, List<int>>{};
      for (var id = 0; id < n; id++) {
        final l = gz(directory([(id, 1, id * t.length, t.length)]));
        rootEntries.add((id, 0, leaves.length, l.length));
        leaves.addAll(l);
        tiles[id] = goodTile();
      }
      final file = pmtiles(
        tiles: tiles,
        root: gz(directory(rootEntries)),
        leaves: leaves,
      );
      final p = await SafePmTiles.open(write(file));
      final zxy = [
        for (var z = 0; z <= 2; z++)
          for (var x = 0; x < 1 << z; x++)
            for (var y = 0; y < 1 << z; y++)
              if (tileId(z, x, y) < n) (z, x, y),
      ];
      expect(zxy, hasLength(n));
      for (var round = 0; round < 2; round++) {
        final all = await Future.wait([
          for (final (z, x, y) in [...zxy, ...zxy.reversed]) p.tile(z, x, y),
        ]);
        expect(all, everyElement(goodTile()));
      }
    });

    /// A file whose tile 0 is [pointers] leaves deep, then in a last leaf.
    /// Uncompressed, so every pointer leaf is 6 bytes: offsets from 128 up
    /// are two-byte varints.
    Uint8List chain(int pointers) {
      final tile = goodTile();
      const pad = 128, size = 6;
      List<int> to(int offset, int length) =>
          directory([(0, 0, offset, length)], zeroOffsets: false);
      final last = directory([(0, 1, 0, tile.length)], zeroOffsets: false);
      final leaves = <int>[...List.filled(pad, 0)];
      for (var i = 0; i < pointers; i++) {
        final l = to(
          pad + (i + 1) * size,
          i + 1 < pointers ? size : last.length,
        );
        expect(l.length, size);
        leaves.addAll(l);
      }
      leaves.addAll(last);
      return pmtiles(
        tiles: {0: tile},
        internal: 1,
        tileComp: 1,
        root: to(pad, pointers > 0 ? size : last.length),
        leaves: leaves,
      );
    }

    test('leaf chains up to the cap are read, deeper ones refused', () async {
      const d = PmTilesLimits.maxLeafDepth;
      final p = await SafePmTiles.open(write(chain(d - 1)));
      expect(await p.tile(0, 0, 0), goodTile());
      await expectTileRefused(chain(d), 0, 0, 0);
    });
  });

  group('unpacking', () {
    test('gzip output is capped', () {
      final bomb = Uint8List.fromList(gzip.encode(Uint8List(64 << 20)));
      expect(bomb.length, lessThan(100 << 10));
      expect(() => unpack(bomb, 2, 1 << 20, 'bomb'), throwsFormat);
      expect(unpack(bomb, 2, 64 << 20, 'bomb').length, 64 << 20);
    });

    test('broken and cut gzip data is refused', () {
      final g = Uint8List.fromList(gzip.encode(List.filled(1000, 7)));
      expect(unpack(g, 2, 2000, 'ok'), List.filled(1000, 7));
      expect(
        () =>
            unpack(Uint8List.sublistView(g, 0, g.length - 10), 2, 2000, 'cut'),
        throwsFormat,
      );
      final bad = Uint8List.fromList(g)..[12] ^= 0xff;
      expect(() => unpack(bad, 2, 2000, 'bad'), throwsFormat);
      expect(() => unpack(Uint8List(10), 2, 2000, 'zeros'), throwsFormat);
    });

    test('an uncompressed part over the cap is refused', () {
      expect(() => unpack(Uint8List(11), 1, 10, 'x'), throwsFormat);
    });

    test('a tile bomb is refused when read', () async {
      final bomb = gzip.encode(Uint8List(PmTilesLimits.maxTileDataBytes + 1));
      final file = pmtiles(tiles: {0: goodTile()}, tileComp: 2);
      // Replace tile 0 with the bomb: rebuild with the bomb as stored data.
      final data = <int>[...bomb];
      final root = gz(directory([(0, 1, 0, data.length)]));
      final b = BytesBuilder()
        ..add(file.sublist(0, PmTilesHeader.length))
        ..add(root);
      final meta = gz('{}'.codeUnits);
      b
        ..add(meta)
        ..add(data);
      final out = b.takeBytes();
      final d = ByteData.sublistView(out);
      const h = PmTilesHeader.length;
      u64(d, 0x10, root.length);
      u64(d, 0x18, h + root.length);
      u64(d, 0x20, meta.length);
      u64(d, 0x28, h + root.length + meta.length);
      u64(d, 0x30, 0);
      u64(d, 0x38, h + root.length + meta.length);
      u64(d, 0x40, data.length);
      await expectTileRefused(out, 0, 0, 0);
    });
  });

  group('map tiles', () {
    test('a tile made here passes and decodes', () {
      final s = checkMvt(goodTile());
      expect(s.features, 3);
      final t = decodeMvt(goodTile());
      expect(t.layers.single.features, hasLength(3));
      expect(t.layers.single.features[2].parts, hasLength(1));
      expect(checkMvt(Uint8List(0)).layers, 0, reason: 'empty tile');
    });

    test('crafted tiles are refused', () {
      List<int> one(
        List<int> f, {
        List<List<int>>? keys,
        List<List<int>>? values,
      }) => tileOf([
        layer([f], keys: keys, values: values),
      ]);
      for (final (why, tile) in <(String, List<int>)>[
        ('unknown tile field', lenField(4, [])),
        ('group wire type', field(3, 3)),
        ('length past end', [...field(3, 2), ...varint(100), 1, 2]),
        ('endless varint', [...field(3, 0), ...List.filled(11, 0x80)]),
        (
          'too many layers',
          [
            for (var i = 0; i <= MvtLimits.maxLayers; i++)
              ...lenField(3, layer([])),
          ],
        ),
        ('layer without name', lenField(3, varField(15, 2))),
        ('layer without version', lenField(3, lenField(1, [0x61]))),
        ('layer version 9', tileOf([layer([], version: 9)])),
        ('extent 0', tileOf([layer([], extent: 0)])),
        ('extent huge', tileOf([layer([], extent: 1 << 20)])),
        ('unknown layer field', lenField(3, [...layer([]), ...varField(9, 1)])),
        (
          'two names',
          lenField(3, [
            ...layer([]),
            ...lenField(1, [0x61]),
          ]),
        ),
        (
          'long string',
          tileOf([
            layer([], keys: [List.filled(MvtLimits.maxStringBytes + 1, 0x61)]),
          ]),
        ),
        ('empty value', one(feature(1, pointGeom), values: [[]])),
        (
          'unknown value field',
          one(feature(1, pointGeom), values: [varField(9, 1)]),
        ),
        ('tag names missing key', one(feature(1, pointGeom, tags: [1, 0]))),
        ('tag names missing value', one(feature(1, pointGeom, tags: [0, 1]))),
        ('odd tags', one(feature(1, pointGeom, tags: [0]))),
        ('tag over 32 bits', one(feature(1, pointGeom, tags: [1 << 33, 0]))),
        ('geometry type 4', one(feature(4, pointGeom))),
        (
          'repeated geometry',
          one([...feature(1, pointGeom), ...packed(4, pointGeom)]),
        ),
        (
          'unknown feature field',
          one([...feature(1, pointGeom), ...varField(7, 1)]),
        ),
        ('point without geometry', one(feature(1, []))),
        ('point short', one(feature(1, [cmd(1, 2), 1, 2, 3]))),
        ('point long', one(feature(1, [...pointGeom, 4]))),
        ('point with LineTo', one(feature(1, [cmd(2, 1), 1, 2]))),
        ('line without geometry', one(feature(2, []))),
        ('line cut off', one(feature(2, lineGeom.sublist(0, 6)))),
        ('line without LineTo', one(feature(2, [cmd(1, 1), 1, 1]))),
        ('line with LineTo(0)', one(feature(2, [cmd(1, 1), 1, 1, cmd(2, 0)]))),
        (
          'line with MoveTo(2)',
          one(feature(2, [cmd(1, 2), 1, 1, 1, 1, cmd(2, 1), 1, 1])),
        ),
        (
          'huge LineTo count',
          one(feature(2, [cmd(1, 1), 1, 1, cmd(2, (1 << 29) - 1), 1, 1])),
        ),
        ('polygon without geometry', one(feature(3, []))),
        (
          'polygon without ClosePath',
          one(feature(3, squareGeom.sublist(0, 9))),
        ),
        (
          'line far outside the tile',
          one(
            feature(2, [
              cmd(1, 1), zz(0), zz(0), //
              cmd(2, 2), zz(1 << 30), zz(0), zz(1 << 30), zz(0),
            ]),
          ),
        ),
        (
          'polygon far outside the tile',
          one(
            feature(3, [
              cmd(1, 1), zz(-(9 * 4096)), zz(0), //
              cmd(2, 2), zz(100), zz(0), zz(0), zz(100),
              cmd(7, 1),
            ]),
          ),
        ),
        ('point far outside', one(feature(1, [cmd(1, 1), zz(9 * 4097), 0]))),
        (
          'second line far outside, by small steps',
          one(
            feature(2, [
              cmd(1, 1), zz(8 * 4096), 0, cmd(2, 1), zz(100), 0, //
              cmd(1, 1), zz(4096), 0, cmd(2, 1), zz(100), 0,
            ]),
          ),
        ),
        (
          'long layer name',
          tileOf([layer([], name: 'a' * (MvtLimits.maxStringBytes + 1))]),
        ),
        // A 10-byte varint with bit 63 set: negative here, while the decoder
        // keeps its low 32 bits (1, 2 or 3) and would read the short
        // geometry unchecked.
        for (final t in [1, 2, 3])
          (
            'geometry type $t over 64 bits',
            one([
              ...field(3, 0),
              ...[
                0x80 | t,
                0x80,
                0x80,
                0x80,
                0x80,
                0x80,
                0x80,
                0x80,
                0x80,
                0x01,
              ],
              ...packed(4, [1]),
            ]),
          ),
      ]) {
        expect(
          () => checkMvt(Uint8List.fromList(tile)),
          throwsFormat,
          reason: why,
        );
      }
    });

    test('a polygon that starts with a hole decodes', () {
      // Wound the other way; the renderer copes, so it is not refused.
      final b = Uint8List.fromList(
        tileOf([
          layer([
            feature(3, [
              cmd(1, 1), zz(0), zz(0), //
              cmd(2, 3), zz(0), zz(100), zz(100), zz(0), zz(0), zz(-100),
              cmd(7, 1),
            ]),
          ]),
        ]),
      );
      checkMvt(b);
      drawAll(b);
    });

    test('coordinates up to 8 extents outside the tile are allowed', () {
      Uint8List at(int x) => Uint8List.fromList(
        tileOf([
          layer([
            feature(1, [cmd(1, 1), zz(x), 0]),
          ]),
        ]),
      );
      checkMvt(at(4096 + 8 * 4096));
      checkMvt(at(-8 * 4096));
      expect(() => checkMvt(at(4096 + 8 * 4096 + 1)), throwsFormat);
      expect(() => checkMvt(at(-8 * 4096 - 1)), throwsFormat);
    });

    test('a buffer around the tile is allowed', () {
      checkMvt(
        Uint8List.fromList(
          tileOf([
            layer([
              feature(1, [cmd(1, 1), zz(-4096 * 7), zz(4096 * 8)]),
            ]),
          ]),
        ),
      );
    });

    test('too much text in one tile is refused', () {
      final s = List.filled(MvtLimits.maxStringBytes, 0x61);
      final n = MvtLimits.maxStringBytesPerTile ~/ s.length + 1;
      final b = tileOf([
        layer([], keys: [for (var i = 0; i < n; i++) s]),
      ]);
      expect(() => checkMvt(Uint8List.fromList(b)), throwsFormat);
    });

    test('what follows a polygon ring of zero area is checked too', () {
      // The renderer reads on after it.
      final flat = [cmd(1, 1), 0, 0, cmd(2, 1), zz(5), 0, cmd(7, 1)];
      Uint8List tile(List<int> geometry) => Uint8List.fromList(
        tileOf([
          layer([feature(3, geometry)]),
        ]),
      );
      checkMvt(tile(flat));
      checkMvt(tile([...flat, ...squareGeom]));
      expect(() => checkMvt(tile([...flat, 99])), throwsFormat);
      expect(
        () => checkMvt(
          tile([
            ...flat, cmd(1, 1), zz(9 * 4097), 0, //
            cmd(2, 2), zz(100), 0, 0, zz(100), cmd(7, 1),
          ]),
        ),
        throwsFormat,
      );
    });

    test('each point is relative to the one before', () {
      Uint8List points(int step) => Uint8List.fromList(
        tileOf([
          layer([
            feature(1, [cmd(1, 2), zz(step), 0, zz(step), 0]),
          ]),
        ]),
      );
      checkMvt(points(4 * 4096));
      final p = decodeMvt(points(4 * 4096)).layers.single.features.single;
      expect(p.parts.single[2], 8 * 4096);
      expect(() => checkMvt(points(5 * 4096)), throwsFormat);
    });

    test('lines that would take long to draw are refused', () {
      // Segments of 8 extents across the tile and back.
      Uint8List zigzag(int type, int segments) => Uint8List.fromList(
        tileOf([
          layer([
            feature(type, [
              cmd(1, 1), 0, 0, cmd(2, segments), //
              for (var i = 0; i < segments; i++) ...[
                zz(i.isEven ? 8 * 4096 : -8 * 4096),
                0,
              ],
              if (type == 3) cmd(7, 1),
            ]),
          ]),
        ]),
      );
      for (final type in [2, 3]) {
        expect(checkMvt(zigzag(type, 98)).length, closeTo(784, 1));
        expect(() => checkMvt(zigzag(type, 102)), throwsFormat);
      }
      expect(drawAll(zigzag(2, 98)), isTrue);
      expect(drawAll(Uint8List.fromList(tileOf([layer([])]))), isFalse);
    });

    test('a tile that is shown enlarged may hold less line', () async {
      expect(MvtLimits.lengthAt(15, 15), MvtLimits.maxLength);
      expect(MvtLimits.lengthAt(10, 15), MvtLimits.maxLength);
      expect(MvtLimits.lengthAt(18, 18), MvtLimits.maxLength);
      expect(MvtLimits.lengthAt(13, 13), MvtLimits.maxLength);
      expect(MvtLimits.lengthAt(12, 12), MvtLimits.maxLength / 2);
      expect(MvtLimits.lengthAt(0, 0), lessThan(0.1));
      // 14 extents, back and forth at one place.
      final tile = tileOf([
        layer([
          feature(2, [
            cmd(1, 1), 0, 0, cmd(2, 14 * 4096), //
            for (var i = 0; i < 14 * 4096; i++) ...[zz(i.isEven ? 1 : -1), 0],
          ]),
        ]),
      ]);
      Future<TileResponse> load(int maxZoom) async =>
          (await SafePmTilesProvider.open(
            write(pmtiles(maxZoom: maxZoom, tiles: {0: tile})),
          )).load(const TileKey(0, 0, 0));
      expect(await load(15), isA<TileResponseData>());
      expect(await load(0), isA<TileResponseNotFound>());
    });

    test('more points than labels fit are refused', () {
      Uint8List points(int n) => Uint8List.fromList(
        tileOf([
          layer([
            feature(1, [cmd(1, n), ...List.filled(2 * n, 0)]),
          ]),
        ]),
      );
      expect(checkMvt(points(MvtLimits.maxPoints)).points, 30000);
      expect(() => checkMvt(points(MvtLimits.maxPoints + 1)), throwsFormat);
    });

    test('counts over the caps are refused', () {
      // Features of two bytes each.
      final many = tileOf([
        layer([for (var i = 0; i <= MvtLimits.maxFeatures; i++) <int>[]]),
      ]);
      expect(() => checkMvt(Uint8List.fromList(many)), throwsFormat);
      final geom = [
        cmd(1, 1), 0, 0, //
        cmd(2, MvtLimits.maxGeometryInts ~/ 2),
        ...List.filled(MvtLimits.maxGeometryInts, 0),
      ];
      expect(
        () => checkMvt(
          Uint8List.fromList(
            tileOf([
              layer([feature(2, geom)]),
            ]),
          ),
        ),
        throwsFormat,
      );
      final keys = [
        for (var i = 0; i <= MvtLimits.maxKeysAndValues; i++) [0x61],
      ];
      expect(
        () => checkMvt(Uint8List.fromList(tileOf([layer([], keys: keys)]))),
        throwsFormat,
      );
      final tags = List.filled(MvtLimits.maxTagInts + 2, 0);
      expect(
        () => checkMvt(
          Uint8List.fromList(
            tileOf([
              layer([feature(1, pointGeom, tags: tags)]),
            ]),
          ),
        ),
        throwsFormat,
      );
    });
  });

  group('provider', () {
    test(
      'missing and broken tiles are drawn empty, never thrown as errors',
      () async {
        final file = pmtiles(
          tiles: {
            0: goodTile(),
            1: [0xff, 0xff],
          },
        );
        final p = await SafePmTilesProvider.open(write(file));
        expect(p.minimumZoom, 0);
        expect(p.maximumZoom, 14);
        expect(
          await p.load(const TileKey(0, 0, 0)),
          isA<TileResponseData>().having((r) => r.bytes, 'bytes', goodTile()),
        );
        expect(
          await p.load(const TileKey(1, 0, 0)),
          isA<TileResponseNotFound>(),
        );
        expect(
          await p.load(const TileKey(1, 1, 1)),
          isA<TileResponseNotFound>(),
        );
      },
    );

    test('a tile that cannot be read now is tried again later', () async {
      final path = write(pmtiles());
      final p = await SafePmTilesProvider.open(path);
      File(path).renameSync('$path.away');
      expect(await p.load(const TileKey(1, 0, 0)), isA<TileResponseError>());
      File('$path.away').renameSync(path);
      expect(
        await p.load(const TileKey(1, 0, 0)),
        isNot(isA<TileResponseError>()),
      );
    });

    test('a file cut after opening gives empty tiles', () async {
      final path = write(pmtiles());
      final p = await SafePmTilesProvider.open(path);
      final f = File(path).openSync(mode: FileMode.append)
        ..truncateSync(200)
        ..closeSync();
      expect(f, isNotNull);
      expect(await p.load(const TileKey(1, 0, 0)), isA<TileResponseNotFound>());
    });
  });

  group('map state', () {
    MapState area(String base) => MapState(
      pmtilesPath: base,
      sitesAsset: 'unused',
      sitesPath: sitesPath,
      mockLocation: '34.7376,135.3417',
    );

    test('a crafted base map shows an error instead of the map', () async {
      final dir = Directory('${tmp.path}/m${_n++}')..createSync();
      final base = '${dir.path}/area.pmtiles';
      File(base).writeAsBytesSync(patch(pmtiles(), (d) => d.setUint8(0x62, 3)));
      final s = area(base);
      await s.load();
      expect(s.ready, isFalse);
      expect(s.error, contains('tile compression 3'));
    });

    test('a crafted contours file leaves only the contours out', () async {
      final dir = Directory('${tmp.path}/m${_n++}')..createSync();
      final base = '${dir.path}/area.pmtiles';
      File(fixture).copySync(base);
      File('${dir.path}/area.contours.pmtiles').writeAsBytesSync(
        pmtiles(
          root: GZipCodec(level: 9)
              .encode(Uint8List(PmTilesLimits.maxDirectoryBytes + 1)),
        ),
      );
      final s = area(base);
      await s.load();
      expect(s.error, isNull);
      expect(s.ready, isTrue);
      expect(s.contourTiles, isNull);
    });
  });

  group('real files', () {
    Future<void> survey(String path) async {
      final p = await SafePmTiles.open(path);
      final tiles = MvtStats();
      var slowest = 0;
      Uint8List? largest;
      final m = await p.survey((t) {
        final sw = Stopwatch()..start();
        final s = checkMvt(t);
        slowest = max(slowest, sw.elapsedMicroseconds);
        if (t.length > (largest?.length ?? 0)) largest = t;
        // Every tile that passes must decode without errors.
        drawAll(t);
        tiles.layers = max(tiles.layers, s.layers);
        tiles.features = max(tiles.features, s.features);
        tiles.geometryInts = max(tiles.geometryInts, s.geometryInts);
        tiles.points = max(tiles.points, s.points);
        tiles.length = max(tiles.length, s.length);
        tiles.tagInts = max(tiles.tagInts, s.tagInts);
        tiles.keysAndValues = max(tiles.keysAndValues, s.keysAndValues);
        tiles.maxStringBytes = max(tiles.maxStringBytes, s.maxStringBytes);
        tiles.maxExtent = max(tiles.maxExtent, s.maxExtent);
        tiles.stringBytes = max(tiles.stringBytes, s.stringBytes);
        tiles.outside = max(tiles.outside, s.outside);
      });
      expect(m['tiles'], greaterThan(0));
      // What the provider does on the UI isolate for the largest tile.
      final packed = Uint8List.fromList(gzip.encode(largest!));
      final sw = Stopwatch()..start();
      checkMvt(unpack(packed, 2, PmTilesLimits.maxTileDataBytes, 'largest'));
      // ignore: avoid_print
      print(
        '  slowest check ${slowest ~/ 1000} ms; gunzip and check of the '
        'largest tile ${sw.elapsedMilliseconds} ms',
      );
      // ignore: avoid_print
      print(
        '$path: ${File(path).lengthSync()} bytes, zoom '
        '${p.header.minZoom}–${p.header.maxZoom}\n'
        '  $m\n'
        '  per tile at most: ${tiles.layers} layers, ${tiles.features} '
        'features, ${tiles.points} points, '
        '${tiles.length.round()} extents of line, '
        '${tiles.geometryInts} geometry ints, ${tiles.tagInts} tag '
        'ints, ${tiles.keysAndValues} keys and values, strings of '
        '${tiles.maxStringBytes} bytes (${tiles.stringBytes} in a tile), '
        'extent ${tiles.maxExtent}, coordinates up to ${tiles.outside} '
        'extents outside',
      );
    }

    test('the contours fixture opens and every tile passes', () async {
      await survey(fixture);
    });

    const realDir = String.fromEnvironment('PMTILES_REAL_DIR');
    test(
      'the real files open and every tile passes',
      () async {
        final files = Directory(realDir)
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.pmtiles'))
            .toList();
        expect(files, isNotEmpty);
        for (final f in files) {
          await survey(f.path);
        }
      },
      skip: realDir.isEmpty ? 'set PMTILES_REAL_DIR' : null,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  });

  // One fuzz run (lychnion/lychnion#115): random bytes changed in the
  // contours fixture and in a tile. Every result must be a
  // FormatException or a file whose tiles read; nothing else may escape.
  group('fuzz', () {
    final rnd = Random(1152);

    Uint8List mutate(Uint8List src, int changes, {int? within}) {
      final b = Uint8List.fromList(src);
      for (var i = 0; i < changes; i++) {
        b[rnd.nextInt(within ?? b.length)] = rnd.nextInt(256);
      }
      return b;
    }

    test('PMTiles file', () async {
      final src = File(fixture).readAsBytesSync();
      var opened = 0, tiles = 0;
      for (var round = 0; round < _rounds; round++) {
        // Changes in the first bytes hit the header and the root.
        final b = mutate(
          src,
          1 + rnd.nextInt(8),
          within: rnd.nextBool() ? 600 : null,
        );
        final path = write(b);
        final SafePmTilesProvider p;
        try {
          p = await SafePmTilesProvider.open(path);
        } on FormatException {
          File(path).deleteSync();
          continue;
        }
        opened++;
        for (var z = p.minimumZoom; z <= min(p.maximumZoom, 11); z++) {
          // The tiles around Nishinomiya city hall, and one outside.
          final n = 1 << z;
          final x = (135.3417 + 180) / 360 * n;
          for (final (tx, ty) in [(x.floor(), (n * 0.4).floor()), (0, 0)]) {
            // Anything else is missing or refused: drawn empty.
            if (await p.load(TileKey(z, tx, ty)) case TileResponseData t) {
              drawAll(t.bytes);
              tiles++;
            }
          }
        }
        File(path).deleteSync();
      }
      // ignore: avoid_print
      print(
        'fuzz PMTiles: $opened of $_rounds changed files opened, $tiles tiles read',
      );
    });

    test('map tile', () async {
      // The tile made here and the real contour tiles of the fixture.
      final sources = [goodTile()];
      await (await SafePmTiles.open(fixture)).survey(sources.add);
      var passed = 0;
      for (var round = 0; round < _rounds * 20; round++) {
        final src = sources[round % sources.length];
        final b = mutate(src, 1 + rnd.nextInt(4));
        try {
          checkMvt(b);
        } on FormatException {
          continue;
        }
        passed++;
        // A tile that passes must decode, geometry included.
        drawAll(b);
      }
      // ignore: avoid_print
      print('fuzz map tile: $passed of ${_rounds * 20} changed tiles passed');
    });
  });
}

/// Changed files per run (20 times as many tiles).
/// `flutter test --dart-define=FUZZ_ROUNDS=5000` for a longer run.
const _rounds = int.fromEnvironment('FUZZ_ROUNDS', defaultValue: 150);
