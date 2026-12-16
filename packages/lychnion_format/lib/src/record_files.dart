import 'record.dart';

// The files the app opens, per kind and role, and how large each may be
// (lychnion/lychnion#115). A record with any other file, or with a file
// over its cap, is refused as a whole, from every publisher, Lychnion
// included: in catalogs, on USB sticks, from bases, when installing and
// loading, and on nodes. The sizes are the signed ones, so an oversized
// file is refused before any byte of it is fetched.

const _mib = 1024 * 1024;
const _gib = 1024 * _mib;

/// Largest size in bytes of each kind of file ([RecordFileKind]), far
/// above today's files (lychnion-data, 2026-12: the largest guide is
/// 1.5 MB, base map 26 MB, contour lines 5.1 MB, sites 0.4 MB, walking
/// graph 11.5 MB, inundation tiles 1.5 MB, answer model 4.6 GB, search
/// model 310 MB). The guide, sites, walking-graph and inundation readers
/// use the same caps when they open a file (PackageLimits.fileBytes,
/// EvacSites.maxBytes, RouteGraph.maxBytes, InundationTiles.maxBytes);
/// base maps, contour lines and models are bounded by the signed size and
/// hash of the installed file.
abstract final class FileCaps {
  static const guide = 64 * _mib;
  static const basemap = 2 * _gib;
  static const contours = 1 * _gib;
  static const sites = 32 * _mib;
  static const routes = 64 * _mib;
  static const inundation = 512 * _mib;
  static const chatModel = 32 * _gib;
  static const embedModel = 4 * _gib;
}

/// One kind of file the app opens, with its largest size in bytes.
enum RecordFileKind {
  /// A knowledge package (guide): `<id>.sqlite`.
  guide(FileCaps.guide),

  /// A map area's base map: `<id>.pmtiles`.
  basemap(FileCaps.basemap),

  /// Contour lines: `<id>.contours.pmtiles`, or `<id>.pmtiles` for an
  /// item of its own whose id ends in `.contours`.
  contours(FileCaps.contours),

  /// Evacuation sites (SQLite): `<id>.sites.sqlite`.
  sites(FileCaps.sites),

  /// The walking graph: `<id>.routes.bin`.
  routes(FileCaps.routes),

  /// Tsunami inundation tiles (MBTiles): `<id>.inundation.mbtiles`.
  inundation(FileCaps.inundation),

  /// An answer model (role `chat`): one `.gguf` (llama.cpp) or
  /// `.litertlm` (LiteRT-LM) file.
  chatModel(FileCaps.chatModel),

  /// A search model (role `embed`): one `.gguf` file.
  embedModel(FileCaps.embedModel);

  const RecordFileKind(this.maxBytes);

  /// The largest size accepted, in bytes.
  final int maxBytes;
}

/// What the map loaders open: name ending → kind (`<id>` + ending).
const _mapEndings = {
  '.sites.sqlite': RecordFileKind.sites,
  '.routes.bin': RecordFileKind.routes,
  '.inundation.mbtiles': RecordFileKind.inundation,
  '.contours.pmtiles': RecordFileKind.contours,
  '.pmtiles': RecordFileKind.basemap,
};

/// What the app opens [name] as, in a record of [kind] and [role] with id
/// [id]; null when it never opens such a file. Endings are compared with
/// case, as the loaders do.
///
/// - `package`: `<id>.sqlite`, nothing else.
/// - `map`: `<id>.pmtiles` (base map; contour lines when the name ends in
///   `.contours.pmtiles`), `<id>.contours.pmtiles`, `<id>.sites.sqlite`,
///   `<id>.routes.bin`, `<id>.inundation.mbtiles`.
/// - `model`, role `chat`: a `.gguf` or `.litertlm` file; role `embed`: a
///   `.gguf` file. Model files keep their upstream names.
/// - Any other kind, or a model of another role: nothing.
RecordFileKind? recordFileKind(
  String kind,
  String? role,
  String id,
  String name,
) {
  switch (kind) {
    case 'package':
      return name == '$id.sqlite' ? RecordFileKind.guide : null;
    case 'map':
      if (!name.startsWith('$id.')) return null;
      final rest = name.substring(id.length);
      final k = _mapEndings[rest];
      if (k == RecordFileKind.basemap && name.endsWith('.contours.pmtiles')) {
        return RecordFileKind.contours;
      }
      return k;
    case 'model':
      return switch (role) {
        'chat' when name.endsWith('.gguf') || name.endsWith('.litertlm') =>
          RecordFileKind.chatModel,
        'embed' when name.endsWith('.gguf') => RecordFileKind.embedModel,
        _ => null,
      };
  }
  return null;
}

/// Why a record's files are refused ([recordFileProblem]).
enum RecordFileProblem {
  /// A file the app never opens for that kind and role (an unexpected
  /// name or ending), or two files of one kind.
  unknownFile,

  /// A file larger than the cap of its kind ([RecordFileKind.maxBytes]).
  tooLarge,
}

/// Why the app refuses [r] for its files, or null when every file is one
/// it opens ([recordFileKind]), each kind at most once, and each within
/// its cap. Checked on the signed sizes, so before any download.
RecordFileProblem? recordFileProblem(PackageRecord r) {
  final seen = <RecordFileKind>{};
  var tooLarge = false;
  for (final f in r.files) {
    final k = recordFileKind(r.kind, r.role, r.id, f.name);
    // Two files of one kind: the loaders would open only one of them.
    if (k == null || !seen.add(k)) return RecordFileProblem.unknownFile;
    if (f.size > k.maxBytes) tooLarge = true;
  }
  return tooLarge ? RecordFileProblem.tooLarge : null;
}
