import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart';

import 'mvt_check.dart';

/// Reading the map and contour files (PMTiles v3) of a package
/// (lychnion/lychnion#115).
///
/// A publisher the user added can sign a crafted file. PMTiles readers
/// made for trusted files gunzip directories, metadata and tiles without
/// a limit and follow any offset. [SafePmTiles] reads the format itself
/// (https://github.com/protomaps/PMTiles/blob/main/spec/v3/spec.md) and
/// throws a [FormatException] for anything outside [PmTilesLimits].
abstract final class PmTilesLimits {
  // Measured on the real files of release 2026.12.0: central Tokyo
  // (21,778,701 bytes, 257 directory entries) and its contours (318,115
  // bytes, 215 entries); see test/pmtiles_hardening_test.dart. The caps are
  // far above those numbers.

  /// The header and the root directory are in the first 16 KiB (spec).
  static const headAndRootBytes = 16384;

  /// A root or leaf directory, unpacked (real: at most 1,555 bytes; a
  /// go-pmtiles leaf of a large area holds some thousand entries).
  static const maxDirectoryBytes = 2 << 20;

  /// A leaf directory as stored (real: no leaf directories; a large area
  /// would have leaves of some kilobytes).
  static const maxLeafBytes = 1 << 20;

  /// Entries in one directory (real: at most 257). Kept in typed lists,
  /// so a directory at the cap takes 2.4 MB.
  static const maxEntries = 100000;

  /// Leaf levels below the root (real: none; writers use at most one).
  static const maxLeafDepth = 3;

  /// The JSON metadata as stored and unpacked (real: at most 1,180 and
  /// 8,189 bytes). Small, as deeply nested JSON takes about 40 bytes of
  /// memory per byte.
  static const maxMetadataBytes = 256 << 10;
  static const maxMetadataJsonBytes = 256 << 10;

  /// A tile as stored and unpacked (real: at most 237,378 and 475,259
  /// bytes). [checkMvt] then caps what the tile holds.
  static const maxTileBytes = 2 << 20;
  static const maxTileDataBytes = 4 << 20;

  /// Highest zoom level (real: 15).
  static const maxZoom = 22;
}

/// The checked header of a PMTiles v3 file.
class PmTilesHeader {
  PmTilesHeader._(this._d);

  final ByteData _d;

  int _u64(int at) => _d.getUint64(at, Endian.little);

  int get rootOffset => _u64(0x08);
  int get rootLength => _u64(0x10);
  int get metadataOffset => _u64(0x18);
  int get metadataLength => _u64(0x20);
  int get leafOffset => _u64(0x28);
  int get leafLength => _u64(0x30);
  int get tileDataOffset => _u64(0x38);
  int get tileDataLength => _u64(0x40);
  int get internalCompression => _d.getUint8(0x61);
  int get tileCompression => _d.getUint8(0x62);
  int get tileType => _d.getUint8(0x63);
  int get minZoom => _d.getUint8(0x64);
  int get maxZoom => _d.getUint8(0x65);
  double _e7(int at) => _d.getInt32(at, Endian.little) / 1e7;
  double get minLon => _e7(0x66);
  double get minLat => _e7(0x6a);
  double get maxLon => _e7(0x6e);
  double get maxLat => _e7(0x72);
  double get centerLon => _e7(0x77);
  double get centerLat => _e7(0x7b);

  /// Compression values (spec): only none and gzip are read.
  static const none = 1, gzip = 2;

  /// Tile type MVT (spec).
  static const mvt = 1;

  static const length = 127;

  /// Parses and checks the header in [head], the first bytes of a file of
  /// [fileSize] bytes.
  static PmTilesHeader parse(Uint8List head, int fileSize, String path) {
    Never bad(String what) => throw FormatException('$path: $what');
    if (head.length < length) bad('too short for a PMTiles file');
    final h = PmTilesHeader._(ByteData.sublistView(head, 0, length));
    if (ascii.decode(head.sublist(0, 7), allowInvalid: true) != 'PMTiles') {
      bad('not a PMTiles file');
    }
    if (head[7] != 3) bad('PMTiles version ${head[7]}, not 3');
    // Every section must be inside the file, after the header. A u64 over
    // 2^63 reads as negative.
    void section(String name, int offset, int len, int max) {
      // An empty section may have any offset inside the file.
      if ((offset < length && len != 0) ||
          offset < 0 ||
          len < 0 ||
          offset > fileSize) {
        bad('$name offset $offset is outside the file');
      }
      if (len > fileSize - offset) bad('$name runs past the end of the file');
      if (len > max) bad('$name is $len bytes, more than $max');
    }

    section(
      'root directory',
      h.rootOffset,
      h.rootLength,
      PmTilesLimits.headAndRootBytes,
    );
    if (h.rootLength == 0 ||
        h.rootOffset + h.rootLength > PmTilesLimits.headAndRootBytes) {
      bad('the root directory is not in the first 16 KiB');
    }
    section(
      'metadata',
      h.metadataOffset,
      h.metadataLength,
      PmTilesLimits.maxMetadataBytes,
    );
    section('leaf directories', h.leafOffset, h.leafLength, fileSize);
    section('tile data', h.tileDataOffset, h.tileDataLength, fileSize);
    // brotli (3), zstd (4) and unknown (0) are refused: there is no
    // bounded decoder for them here.
    for (final (name, c) in [
      ('internal', h.internalCompression),
      ('tile', h.tileCompression),
    ]) {
      if (c != none && c != gzip) bad('$name compression $c');
    }
    if (h.tileType != mvt) bad('tile type ${h.tileType}, not vector tiles');
    if (h.minZoom > h.maxZoom || h.maxZoom > PmTilesLimits.maxZoom) {
      bad('zoom levels ${h.minZoom}–${h.maxZoom}');
    }
    bool lon(double v) => v >= -180 && v <= 180;
    bool lat(double v) => v >= -90 && v <= 90;
    if (!lon(h.minLon) ||
        !lon(h.maxLon) ||
        !lat(h.minLat) ||
        !lat(h.maxLat) ||
        h.minLon > h.maxLon ||
        h.minLat > h.maxLat ||
        !lon(h.centerLon) ||
        !lat(h.centerLat)) {
      bad('bounds are not on the earth');
    }
    return h;
  }
}

/// Unpacks [data] (gzip or none, [compression]) into at most [max] bytes;
/// stops as soon as the output passes [max].
@visibleForTesting
Uint8List unpack(Uint8List data, int compression, int max, String what) {
  if (compression == PmTilesHeader.none) {
    if (data.length > max) {
      throw FormatException('$what: ${data.length} bytes, more than $max');
    }
    return data;
  }
  // gzip only (as the spec says), whose last 4 bytes give the unpacked
  // size: dart:io does not notice gzip data that was cut off.
  final n = data.length;
  if (n < 18 || data[0] != 0x1f || data[1] != 0x8b) {
    throw FormatException('$what: not gzip data');
  }
  final size = ByteData.sublistView(data, n - 4).getUint32(0, Endian.little);
  final out = _CappedSink(max, what);
  final sink = zlib.decoder.startChunkedConversion(out);
  try {
    // Fed in small pieces, so a gzip bomb is stopped after a little output.
    for (var i = 0; i < data.length; i += 4096) {
      final end = i + 4096 < data.length ? i + 4096 : data.length;
      sink.add(Uint8List.sublistView(data, i, end));
    }
    sink.close();
  } on FormatException catch (e) {
    if (e.message.startsWith(what)) rethrow;
    throw FormatException('$what: bad gzip data');
  } on Exception {
    throw FormatException('$what: bad gzip data');
  }
  final b = out.bytes;
  if (!out.closed || b.length & 0xffffffff != size) {
    throw FormatException('$what: gzip data cut off');
  }
  return b;
}

class _CappedSink implements Sink<List<int>> {
  _CappedSink(this.max, this.what);

  final int max;
  final String what;
  final _b = BytesBuilder(copy: true);
  bool closed = false;

  @override
  void add(List<int> data) {
    if (_b.length + data.length > max) {
      throw FormatException('$what: unpacks to more than $max bytes');
    }
    _b.add(data);
  }

  @override
  void close() => closed = true;

  Uint8List get bytes => _b.takeBytes();
}

/// A directory: entries sorted by tile id, as parallel lists.
class _Directory {
  _Directory(this.ids, this.runs, this.lengths, this.offsets);

  final Int64List ids, offsets;
  final Uint32List runs, lengths;

  /// Index of the last entry with an id not above [id], or -1.
  int find(int id) {
    var lo = 0, hi = ids.length - 1, found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (ids[mid] <= id) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }
}

/// A PMTiles v3 file of vector tiles, checked on opening and on each read.
class SafePmTiles {
  SafePmTiles._(this.path, this.fileSize, this.header, this._root);

  final String path;
  final int fileSize;
  final PmTilesHeader header;
  final _Directory _root;

  /// Recently used leaf directories, by offset.
  final _leaves = <int, Future<_Directory>>{};
  static const _leafCacheSize = 8;

  /// Opens and checks the file at [path]: header, root directory and
  /// metadata. Throws a [FormatException] for a file that is not a
  /// PMTiles v3 file of vector tiles within [PmTilesLimits], and a
  /// [FileSystemException] if it cannot be read.
  static Future<SafePmTiles> open(String path) async {
    final size = await File(path).length();
    final head = await _readAt(
      path,
      0,
      size < PmTilesLimits.headAndRootBytes
          ? size
          : PmTilesLimits.headAndRootBytes,
    );
    final h = PmTilesHeader.parse(head, size, path);
    final root = _parseDirectory(
      unpack(
        Uint8List.sublistView(head, h.rootOffset, h.rootOffset + h.rootLength),
        h.internalCompression,
        PmTilesLimits.maxDirectoryBytes,
        '$path: root directory',
      ),
      h,
      '$path: root directory',
    );
    final p = SafePmTiles._(path, size, h, root);
    await p.metadata();
    return p;
  }

  /// The JSON metadata, which must be an object.
  Future<Map<String, Object?>> metadata() async {
    final h = header;
    if (h.metadataLength == 0) return const {};
    final raw = await _readAt(path, h.metadataOffset, h.metadataLength);
    final json = unpack(
      raw,
      h.internalCompression,
      PmTilesLimits.maxMetadataJsonBytes,
      '$path: metadata',
    );
    final Object? m;
    try {
      m = jsonDecode(utf8.decode(json));
    } on FormatException {
      throw FormatException('$path: metadata is not JSON');
    }
    if (m is! Map<String, Object?>) {
      throw FormatException('$path: metadata is not a JSON object');
    }
    return m;
  }

  /// The unpacked tile at [z]/[x]/[y], or null if the file has none.
  /// Throws a [FormatException] for a broken directory or tile.
  Future<Uint8List?> tile(int z, int x, int y) async {
    final h = header;
    if (z < h.minZoom || z > h.maxZoom || x < 0 || y < 0) return null;
    if (x >= 1 << z || y >= 1 << z) return null;
    final id = tileId(z, x, y);
    var dir = _root;
    final seen = <int>{};
    for (var depth = 0; ; depth++) {
      final i = dir.find(id);
      if (i < 0) return null;
      final offset = dir.offsets[i], length = dir.lengths[i];
      if (dir.runs[i] > 0) {
        if (id >= dir.ids[i] + dir.runs[i]) return null;
        final raw = await _readAt(path, h.tileDataOffset + offset, length);
        return unpack(
          raw,
          h.tileCompression,
          PmTilesLimits.maxTileDataBytes,
          '$path: tile $z/$x/$y',
        );
      }
      // A leaf directory. Loops and deep chains are refused.
      if (depth >= PmTilesLimits.maxLeafDepth) {
        throw FormatException('$path: leaf directories nested too deep');
      }
      if (!seen.add(offset)) {
        throw FormatException('$path: leaf directories form a loop');
      }
      dir = await _leaf(offset, length);
    }
  }

  Future<_Directory> _leaf(int offset, int length) {
    final cached = _leaves.remove(offset);
    if (cached != null) {
      _leaves[offset] = cached;
      return cached;
    }
    final what = '$path: leaf directory at $offset';
    Future<_Directory> load() async => _parseDirectory(
      unpack(
        await _readAt(path, header.leafOffset + offset, length),
        header.internalCompression,
        PmTilesLimits.maxDirectoryBytes,
        what,
      ),
      header,
      what,
    );
    final f = load();
    _leaves[offset] = f;
    // A failed read is not kept.
    unawaited(
      f.then<void>(
        (_) {},
        onError: (Object _) {
          // Not the failed future itself, which would be an unhandled error.
          if (identical(_leaves[offset], f)) unawaited(_leaves.remove(offset));
        },
      ),
    );
    if (_leaves.length > _leafCacheSize) {
      unawaited(_leaves.remove(_leaves.keys.first));
    }
    return f;
  }

  /// Walks every directory and tile, for the tests that measure real
  /// files against [PmTilesLimits]; [onTile] gets each unpacked tile.
  @visibleForTesting
  Future<Map<String, int>> survey(void Function(Uint8List tile) onTile) async {
    final h = header;
    final m = <String, int>{
      'metadata stored': h.metadataLength,
      'metadata unpacked': utf8.encode(jsonEncode(await metadata())).length,
      'leaf directories': 0,
      'leaf depth': 0,
      'entries': 0,
      'directory unpacked': 0,
      'leaf stored': 0,
      'tile stored': 0,
      'tile unpacked': 0,
      'tiles': 0,
    };
    void most(String k, int v) {
      if (v > m[k]!) m[k] = v;
    }

    final root = unpack(
      await _readAt(path, h.rootOffset, h.rootLength),
      h.internalCompression,
      PmTilesLimits.maxDirectoryBytes,
      'root',
    );
    most('directory unpacked', root.length);
    Future<void> walk(_Directory d, int depth) async {
      most('entries', d.ids.length);
      most('leaf depth', depth);
      for (var i = 0; i < d.ids.length; i++) {
        if (d.runs[i] == 0) {
          m['leaf directories'] = m['leaf directories']! + 1;
          most('leaf stored', d.lengths[i]);
          final raw = await _readAt(
            path,
            h.leafOffset + d.offsets[i],
            d.lengths[i],
          );
          final b = unpack(
            raw,
            h.internalCompression,
            PmTilesLimits.maxDirectoryBytes,
            'leaf',
          );
          most('directory unpacked', b.length);
          await walk(_parseDirectory(b, h, 'leaf'), depth + 1);
          continue;
        }
        most('tile stored', d.lengths[i]);
        final t = unpack(
          await _readAt(path, h.tileDataOffset + d.offsets[i], d.lengths[i]),
          h.tileCompression,
          PmTilesLimits.maxTileDataBytes,
          'tile',
        );
        most('tile unpacked', t.length);
        m['tiles'] = m['tiles']! + 1;
        onTile(t);
      }
    }

    await walk(_root, 0);
    return m;
  }

  /// Reads [length] bytes at [offset]; a file that is shorter now than
  /// when it was opened gives a [FormatException].
  static Future<Uint8List> _readAt(String path, int offset, int length) async {
    final f = await File(path).open();
    try {
      await f.setPosition(offset);
      final b = await f.read(length);
      if (b.length != length) {
        throw FormatException('$path: cut off at ${offset + b.length}');
      }
      return b;
    } finally {
      await f.close();
    }
  }
}

/// Parses and checks a directory: at most [PmTilesLimits.maxEntries]
/// entries, ids ascending without overlaps, every tile and leaf inside its
/// section and within its size cap, and nothing after the last entry.
_Directory _parseDirectory(Uint8List b, PmTilesHeader h, String what) {
  Never bad(String why) => throw FormatException('$what: $why');
  final r = _Varints(b, bad);
  final n = r.next();
  // Every entry takes at least 4 bytes: checked before anything is
  // allocated.
  if (n > PmTilesLimits.maxEntries || n > b.length ~/ 4) {
    bad('$n entries');
  }
  final lastId = lastTileId(h.maxZoom);
  final ids = Int64List(n), offsets = Int64List(n);
  final runs = Uint32List(n), lengths = Uint32List(n);
  var id = 0;
  for (var i = 0; i < n; i++) {
    final d = r.next();
    if (i > 0 && d == 0) bad('tile ids not ascending');
    id += d;
    if (id > lastId) bad('tile id $id above zoom ${h.maxZoom}');
    ids[i] = id;
  }
  for (var i = 0; i < n; i++) {
    runs[i] = r.u32();
  }
  for (var i = 0; i < n; i++) {
    lengths[i] = r.u32();
    if (lengths[i] == 0) bad('an entry of length 0');
  }
  for (var i = 0; i < n; i++) {
    final v = r.next();
    if (v == 0) {
      if (i == 0) bad('first offset 0');
      offsets[i] = offsets[i - 1] + lengths[i - 1];
    } else {
      offsets[i] = v - 1;
    }
    final leaf = runs[i] == 0;
    final (section, cap) = leaf
        ? (h.leafLength, PmTilesLimits.maxLeafBytes)
        : (h.tileDataLength, PmTilesLimits.maxTileBytes);
    if (lengths[i] > cap) bad('an entry of ${lengths[i]} bytes');
    if (offsets[i] > section - lengths[i]) bad('an entry outside its section');
    if (!leaf) {
      final last = ids[i] + runs[i] - 1;
      if (last > lastId || (i + 1 < n && last >= ids[i + 1])) {
        bad('tile runs overlap or pass the highest zoom');
      }
    }
  }
  if (!r.atEnd) bad('data after the last entry');
  return _Directory(ids, runs, lengths, offsets);
}

/// The highest tile id at zoom levels up to [z].
@visibleForTesting
int lastTileId(int z) => ((1 << (2 * (z + 1))) - 1) ~/ 3 - 1;

/// The PMTiles tile id of [z]/[x]/[y] (Hilbert order within a zoom level).
@visibleForTesting
int tileId(int z, int x, int y) {
  var acc = ((1 << (2 * z)) - 1) ~/ 3;
  final n = 1 << z;
  for (var s = n >> 1; s > 0; s >>= 1) {
    final rx = (x & s) > 0 ? 1 : 0;
    final ry = (y & s) > 0 ? 1 : 0;
    acc += s * s * ((3 * rx) ^ ry);
    if (ry == 0) {
      if (rx == 1) {
        x = s - 1 - x;
        y = s - 1 - y;
      }
      final t = x;
      x = y;
      y = t;
    }
  }
  return acc;
}

class _Varints {
  _Varints(this.b, this.bad);

  final Uint8List b;
  final Never Function(String) bad;
  int pos = 0;

  bool get atEnd => pos == b.length;

  /// A varint of at most 53 bits (an exact double, and never negative).
  int next() {
    var v = 0;
    for (var shift = 0; shift < 56; shift += 7) {
      if (pos >= b.length) bad('cut off');
      final x = b[pos++];
      v |= (x & 0x7f) << shift;
      if (x < 0x80) {
        if (v >= 1 << 53) bad('a value over 53 bits');
        return v;
      }
    }
    bad('a varint too long');
  }

  int u32() {
    final v = next();
    if (v > 0xffffffff) bad('a value over 32 bits');
    return v;
  }
}

/// The map's tile provider for a PMTiles file (base map or contours),
/// opened with [SafePmTiles]. A tile that is missing, broken or fails
/// [checkMvt] is drawn as empty; one that cannot be read now is tried
/// again a few times.
class SafePmTilesProvider extends VectorTileProvider {
  SafePmTilesProvider._(this.archive, this.cacheKey);

  final SafePmTiles archive;

  /// Opens and checks [path]; throws as [SafePmTiles.open] does.
  static Future<SafePmTilesProvider> open(String path) async {
    final stat = await File(path).stat();
    return SafePmTilesProvider._(
      await SafePmTiles.open(path),
      '$path-${stat.size}-${stat.modified.millisecondsSinceEpoch}',
    );
  }

  /// Names the file's contents (path, size, date): the map keeps decoded
  /// tiles in memory under this key, also after its layer is gone, so a
  /// replaced file needs another one.
  @override
  final String cacheKey;

  /// The tiles are in a local file already.
  @override
  bool get cacheBytesToDisk => false;

  @override
  int get maximumZoom => archive.header.maxZoom;

  @override
  int get minimumZoom => archive.header.minZoom;

  /// Broken tiles reported so far; the log gets the first few.
  int _broken = 0;

  @override
  Future<TileResponse> load(
    TileKey tile, {
    CancellationToken? cancellation,
  }) async {
    try {
      final b = await archive.tile(tile.z, tile.x, tile.y);
      if (b == null) return const TileResponseNotFound();
      checkMvt(b, maxLength: MvtLimits.lengthAt(tile.z, maximumZoom));
      return TileResponseData(b);
    } on FormatException catch (e) {
      if (_broken++ < 5) debugPrint('map tile: $e');
      return const TileResponseNotFound();
    } on FileSystemException catch (e) {
      if (_broken++ < 5) debugPrint('map tile: $e');
      return TileResponseError(e);
    }
  }
}
