import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';
import 'package:sqlite3/sqlite3.dart';

import '../download/download_store.dart';
import '../knowledge/language.dart' show pick;

/// One installed map area, with where it is (lychnion/lychnion#149).
class MapArea {
  const MapArea({
    required this.id,
    required this.titles,
    required this.paths,
    required this.installedAt,
    this.bbox,
  });

  final String id;

  /// Language code → title, from the item's record.
  final Map<String, String> titles;
  final MapPaths paths;
  final DateTime installedAt;

  /// [west, south, east, north] from the sites file, or null when the
  /// file has none (then the area is taken to cover everywhere, but only
  /// when no area with a box covers the position).
  final List<double>? bbox;

  String title(String lang) => pick(titles, lang) ?? id;

  /// Whether [p] lies in the box, widened by [margin] degrees.
  bool covers(LatLng p, {double margin = 0}) {
    final b = bbox;
    if (b == null) return true;
    return p.longitude >= b[0] - margin &&
        p.latitude >= b[1] - margin &&
        p.longitude <= b[2] + margin &&
        p.latitude <= b[3] + margin;
  }

  /// Size of the box in square degrees; areas without a box are the
  /// largest.
  double get _size {
    final b = bbox;
    return b == null ? double.infinity : (b[2] - b[0]) * (b[3] - b[1]);
  }

  /// The installed map areas of [store], with the box of each sites file.
  static List<MapArea> installed(DownloadStore store) => [
    for (final m in store.installedMaps())
      MapArea(
        id: m.item.id,
        titles: m.item.record.texts('title'),
        paths: m.paths,
        installedAt: m.installedAt,
        bbox: readBbox(m.paths.sites),
      ),
  ];

  /// Boxes read before, by sites file path and its size and time: the
  /// choice runs again on every new position and download change.
  static final _boxes = <String, (int, DateTime, List<double>?)>{};

  /// The `bbox` in the meta table of the sites file at [path], or null
  /// when it has none, cannot be read or is not a valid
  /// [west, south, east, north] box.
  static List<double>? readBbox(String path) {
    final FileStat stat;
    try {
      stat = File(path).statSync();
    } on Object {
      return null;
    }
    if (stat.type == FileSystemEntityType.notFound) return null;
    if (_boxes[path] case (final size, final time, final box)
        when size == stat.size && time == stat.modified) {
      return box;
    }
    final (box, readable) = _readBbox(path);
    // A failed read (a file being written) is tried again next time.
    if (readable) _boxes[path] = (stat.size, stat.modified, box);
    return box;
  }

  /// The box, and whether the file could be read at all.
  static (List<double>?, bool) _readBbox(String path) {
    try {
      final db = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        final rows = db.select("SELECT value FROM meta WHERE key = 'bbox'");
        if (rows.isEmpty) return (null, true);
        final List<double> b;
        try {
          b = [
            for (final v in jsonDecode(rows.first['value'] as String) as List)
              (v as num).toDouble(),
          ];
        } on Object {
          return (null, true); // a malformed box: none
        }
        final ok =
            b.length == 4 &&
            b.every((v) => v.isFinite) &&
            b[0] <= b[2] &&
            b[1] <= b[3] &&
            b[0] >= -180 &&
            b[2] <= 180 &&
            b[1] >= -90 &&
            b[3] <= 90;
        return (ok ? b : null, true);
      } finally {
        db.close();
      }
    } on Object {
      return (null, false);
    }
  }
}

/// Margin around an area's box, in degrees (about 5 km), as in
/// EvacSites.covers: someone just outside the edge still gets that area.
const mapAreaMargin = 0.05;

/// The map area to use among [areas] (lychnion/lychnion#149):
///
/// 1. [pinned], the area the user chose by hand, while it is installed;
/// 2. else the area that contains [here]: the smallest box that holds it,
///    else the smallest within [mapAreaMargin]; an area without a box
///    only when no box holds it. [current], the area shown, stays while
///    [here] is within its margin and no smaller box holds [here]: GPS
///    jitter at the edge of two areas does not switch back and forth;
/// 3. else (no position, or outside every area) the area installed since
///    [lastAt], the newest first: a new download is what the user wants
///    to see. An update counts as an install (its marker is new);
/// 4. else [last], the area used before, while it is installed;
/// 5. else the newest installed area.
///
/// Null without areas.
MapArea? chooseMapArea(
  List<MapArea> areas, {
  LatLng? here,
  String? pinned,
  String? current,
  String? last,
  DateTime? lastAt,
}) {
  if (areas.isEmpty) return null;
  MapArea? byId(String? id) =>
      id == null ? null : areas.where((a) => a.id == id).firstOrNull;
  if (byId(pinned) case final a?) return a;
  if (here != null) {
    MapArea? smallest(Iterable<MapArea> c) =>
        c.isEmpty ? null : c.reduce((a, b) => b._size < a._size ? b : a);
    final boxed = areas.where((a) => a.bbox != null);
    final inside = smallest(boxed.where((a) => a.covers(here)));
    final cur = byId(current);
    if (cur != null &&
        cur.bbox != null &&
        cur.covers(here, margin: mapAreaMargin) &&
        (inside == null || inside._size >= cur._size)) {
      return cur;
    }
    final hit =
        inside ??
        smallest(boxed.where((a) => a.covers(here, margin: mapAreaMargin))) ??
        smallest(areas.where((a) => a.bbox == null));
    if (hit != null) return hit;
  }
  final newest = [...areas]
    ..sort((a, b) => b.installedAt.compareTo(a.installedAt));
  if (lastAt != null && newest.first.installedAt.isAfter(lastAt)) {
    return newest.first;
  }
  return byId(last) ?? newest.first;
}

/// Whether to remember [chosen] as the area used last ([last], since
/// [lastAt]): only when it was chosen by hand or from a position
/// ([confirmed]), not as a guess before the first position, and again
/// when an area was installed after [lastAt], so a newer download does
/// not win over the area the user was in.
bool remembersArea(
  MapArea chosen,
  List<MapArea> areas, {
  required bool confirmed,
  String? last,
  DateTime? lastAt,
}) {
  if (!confirmed) return false;
  if (chosen.id != last || lastAt == null) return true;
  return areas.any((a) => a.installedAt.isAfter(lastAt));
}
