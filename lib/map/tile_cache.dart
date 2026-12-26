import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Deletes the map images that earlier versions of the app kept on disk.
/// The map now reads its tiles from the installed file and keeps decoded
/// ones in memory only.
abstract final class OldTileCaches {
  static Future<void>? _done;

  /// Runs once per start; never throws.
  static Future<void> delete() => _done ??= _delete();

  static Future<void> _delete() async {
    try {
      final cache = await getApplicationCacheDirectory();
      final temp = await getTemporaryDirectory();
      await deleteIn(
        cache: cache,
        temp: temp,
        // On Windows and Linux other apps may use the shared folder's name.
        tempIsOurs: Platform.isAndroid || Platform.isIOS || Platform.isMacOS,
      );
    } catch (e) {
      debugPrint('old map tile caches: $e');
    }
  }

  @visibleForTesting
  static Future<void> deleteIn({
    required Directory cache,
    required Directory temp,
    required bool tempIsOurs,
  }) async {
    for (final path in [
      '${cache.path}/map-tiles',
      '${temp.path}/lychnion-map-tiles',
      // The default folder of vector_map_tiles.
      if (tempIsOurs) '${temp.path}/.vector_map',
    ]) {
      try {
        final d = Directory(path);
        if (await d.exists()) await d.delete(recursive: true);
      } catch (e) {
        debugPrint('old map tile caches: $e');
      }
    }
  }
}
