import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:lychnion_format/lychnion_format.dart' show FileCaps;
import 'package:sqlite3/sqlite3.dart';

import '../util/safe_sqlite.dart';

/// Tsunami inundation areas as map tiles, from the MBTiles file written by
/// lychnion-data/tool/build_inundation_tiles.py. Tiles with no inundation are not in the
/// file and draw nothing.
class InundationTiles extends TileProvider {
  InundationTiles._(this._db);

  final Database _db;

  /// Opens the tiles file, or throws a [FormatException] for a file that
  /// is not one or is damaged: any publisher the user added can ship one
  /// (lychnion/lychnion#115).
  static InundationTiles open(String path) => InundationTiles._(
    openPackageSqlite(
      path,
      maxBytes: maxBytes,
      tables: const {
        'tiles': {'zoom_level', 'tile_column', 'tile_row', 'tile_data'},
      },
      // Read a tile at a time: quick_check would read the whole file on
      // the map's thread; a damaged page only fails the tile that meets it.
      quickCheck: false,
    ),
  );

  /// Limits (lychnion/lychnion#115). Nishinomiya's file is 1.5 MB, with
  /// 256 × 256 PNG tiles of at most 10 kB. The file is not read into
  /// memory, so its own limit is only a sanity bound.
  static const maxBytes = FileCaps.inundation, maxTileBytes = 512 << 10;
  static const maxTileSide = 512;

  /// Zoom levels in the file; the map scales the last one up.
  static const minZoom = 10, maxZoom = 16;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final c = coordinates;
    if (_closed || c.z < 0 || c.z > 30) return MemoryImage(_empty);
    try {
      final rows = _db.select(
        // One row, and never a blob larger than a tile may be: a crafted
        // file can repeat a key or hold a huge value.
        'SELECT tile_data FROM tiles '
        'WHERE zoom_level = ? AND tile_column = ? AND tile_row = ? '
        'AND length(tile_data) <= ? LIMIT 1',
        // MBTiles counts rows from the south.
        [c.z, c.x, (1 << c.z) - 1 - c.y, maxTileBytes],
      );
      final data = rows.isEmpty ? null : rows.first['tile_data'];
      return MemoryImage(data is Uint8List && isSmallPng(data) ? data : _empty);
    } on SqliteException catch (e) {
      // A page damaged in a way quick_check did not see: draw nothing.
      debugPrint('inundation tiles: ${e.message}');
      return MemoryImage(_empty);
    }
  }

  /// Whether [data] is a PNG image of at most [maxTileSide] pixels a side
  /// and [maxTileBytes]: anything else is not drawn. The image decoder is
  /// native code, and a small PNG can claim a huge picture.
  @visibleForTesting
  static bool isSmallPng(Uint8List data) {
    const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    if (data.length < 24 || data.length > maxTileBytes) return false;
    for (var i = 0; i < 8; i++) {
      if (data[i] != signature[i]) return false;
    }
    // The first chunk is IHDR: width and height, big endian.
    final b = ByteData.sublistView(data);
    if (String.fromCharCodes(data, 12, 16) != 'IHDR') return false;
    final w = b.getUint32(16), h = b.getUint32(20);
    return w > 0 && h > 0 && w <= maxTileSide && h <= maxTileSide;
  }

  bool _closed = false;

  /// Closes the file; the owner (MapState) calls this. Not `dispose`:
  /// flutter_map calls that each time the layer leaves the map, also when
  /// the user only looks at another hazard and comes back.
  void close() {
    if (_closed) return;
    _closed = true;
    _db.close();
  }

  /// A transparent 1 × 1 PNG.
  static final _empty = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGBgAAAABQABpfZFQAAAAABJRU5ErkJggg==',
  );

  /// Legend colours by lower depth bound (index into depthBounds), as in
  /// lychnion-data/tool/build_inundation_tiles.py.
  static const colours = {
    0: Color(0xFFFFF5A0),
    1: Color(0xFFFFDC82),
    2: Color(0xFFFFB98C),
    3: Color(0xFFFF968C),
    4: Color(0xFFF07396),
    5: Color(0xFFD75FBE),
    6: Color(0xFFA050D2),
    7: Color(0xFF6E3CBE),
    8: Color(0xFF46288C),
  };
}
