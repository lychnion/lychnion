// Which files a record may have, and how large (lychnion/lychnion#115).
import 'package:lychnion_format/lychnion_format.dart';
import 'package:test/test.dart';

/// Every distinct record in lychnion-data (records/, items.json and the
/// catalog of release 2026.12.0), as of 2026-12-16: id, kind, role, files.
const _real = <(String, String, String?, Map<String, int>)>[
  (
    'intl.firstaid.basics',
    'package',
    null,
    {'intl.firstaid.basics.sqlite': 638976},
  ),
  (
    'intl.firstaid.basics',
    'package',
    null,
    {'intl.firstaid.basics.sqlite': 1019904},
  ),
  ('jp.bousai.core', 'package', null, {'jp.bousai.core.sqlite': 1028096}),
  ('jp.bousai.core', 'package', null, {'jp.bousai.core.sqlite': 1519616}),
  ('jp.bousai.core', 'package', null, {'jp.bousai.core.sqlite': 1011712}),
  (
    'jp.map.kushimoto.contours',
    'map',
    null,
    {'jp.map.kushimoto.contours.pmtiles': 4519387},
  ),
  (
    'jp.map.kushimoto',
    'map',
    null,
    {
      'jp.map.kushimoto.pmtiles': 1838588,
      'jp.map.kushimoto.sites.sqlite': 90112,
      'jp.map.kushimoto.routes.bin': 713476,
      'jp.map.kushimoto.inundation.mbtiles': 606208,
    },
  ),
  (
    'jp.map.nishinomiya.contours',
    'map',
    null,
    {'jp.map.nishinomiya.contours.pmtiles': 5104362},
  ),
  (
    'jp.map.nishinomiya',
    'map',
    null,
    {
      'jp.map.nishinomiya.pmtiles': 26211536,
      'jp.map.nishinomiya.sites.sqlite': 401408,
      'jp.map.nishinomiya.routes.bin': 11541028,
      'jp.map.nishinomiya.inundation.mbtiles': 1462272,
    },
  ),
  (
    'jp.map.tokyo-central.contours',
    'map',
    null,
    {'jp.map.tokyo-central.contours.pmtiles': 318115},
  ),
  (
    'jp.map.tokyo-central',
    'map',
    null,
    {
      'jp.map.tokyo-central.pmtiles': 21778701,
      'jp.map.tokyo-central.sites.sqlite': 126976,
      'jp.map.tokyo-central.routes.bin': 7548616,
    },
  ),
  ('jp.outdoor.hiking', 'package', null, {'jp.outdoor.hiking.sqlite': 450560}),
  ('jp.outdoor.hiking', 'package', null, {'jp.outdoor.hiking.sqlite': 638976}),
  ('jp.outdoor.hiking', 'package', null, {'jp.outdoor.hiking.sqlite': 442368}),
  (
    'model.embeddinggemma-2-q8_0',
    'model',
    'embed',
    {'embeddinggemma-2-Q8_0.gguf': 309855456},
  ),
  (
    'model.gemma-4-e2b-litertlm',
    'model',
    'chat',
    {'gemma-4-E2B-it.litertlm': 2588147712},
  ),
  (
    'model.gemma-4-e2b-q4_0',
    'model',
    'chat',
    {'gemma-4-E2B-it-Q4_0.gguf': 2841481184},
  ),
  (
    'model.gemma-4-e4b-q4_0',
    'model',
    'chat',
    {'gemma-4-E4B-it-Q4_0.gguf': 4590807392},
  ),
];

PackageRecord _record(
  String id,
  String kind,
  String? role,
  Map<String, int> files, {
  String publisher = 'lychnion',
}) => PackageRecord.fromJson({
  'format': 1,
  'id': id,
  'kind': kind,
  'role': ?role,
  'version': '1',
  'publisher': publisher,
  'key': 'x',
  'signed': 'x',
  'signature': 'x',
  'files': [
    for (final e in files.entries)
      {'name': e.key, 'size': e.value, 'sha256': '0' * 64},
  ],
});

void main() {
  test('every real record is accepted', () {
    for (final (id, kind, role, files) in _real) {
      expect(
        recordFileProblem(_record(id, kind, role, files)),
        isNull,
        reason: id,
      );
    }
  });

  test('the caps are far above the real files (at least 5 times)', () {
    for (final (id, kind, role, files) in _real) {
      for (final e in files.entries) {
        final k = recordFileKind(kind, role, id, e.key)!;
        expect(k.maxBytes, greaterThanOrEqualTo(5 * e.value), reason: e.key);
      }
    }
  });

  test('the table: what the app opens, per kind and role', () {
    RecordFileKind? k(String kind, String? role, String id, String name) =>
        recordFileKind(kind, role, id, name);
    expect(k('package', null, 'jp.g', 'jp.g.sqlite'), RecordFileKind.guide);
    expect(k('package', null, 'jp.g', 'other.sqlite'), isNull);
    expect(k('package', null, 'jp.g', 'jp.g.x.sqlite'), isNull);
    expect(k('package', null, 'jp.g', 'jp.g.SQLITE'), isNull);
    expect(k('map', null, 'm', 'm.pmtiles'), RecordFileKind.basemap);
    expect(k('map', null, 'm', 'm.contours.pmtiles'), RecordFileKind.contours);
    expect(
      k('map', null, 'm.contours', 'm.contours.pmtiles'),
      RecordFileKind.contours,
    );
    expect(k('map', null, 'm', 'm.sites.sqlite'), RecordFileKind.sites);
    expect(k('map', null, 'm', 'm.routes.bin'), RecordFileKind.routes);
    expect(
      k('map', null, 'm', 'm.inundation.mbtiles'),
      RecordFileKind.inundation,
    );
    expect(k('map', null, 'm', 'm.sqlite'), isNull);
    expect(k('map', null, 'm', 'm.mbtiles'), isNull);
    expect(k('map', null, 'm', 'm.x.pmtiles'), isNull);
    expect(k('map', null, 'm', 'n.pmtiles'), isNull);
    expect(k('model', 'chat', 'x', 'a.gguf'), RecordFileKind.chatModel);
    expect(k('model', 'chat', 'x', 'a.litertlm'), RecordFileKind.chatModel);
    expect(k('model', 'embed', 'x', 'a.gguf'), RecordFileKind.embedModel);
    expect(k('model', 'embed', 'x', 'a.litertlm'), isNull);
    expect(k('model', 'chat', 'x', 'a.bin'), isNull);
    // With case, as the loaders compare.
    expect(k('model', 'chat', 'x', 'a.GGUF'), isNull);
    expect(k('map', null, 'm', 'm.PMTiles'), isNull);
    expect(k('model', null, 'x', 'a.gguf'), isNull);
    expect(k('model', 'vision', 'x', 'a.gguf'), isNull);
    expect(k('font', null, 'x', 'x.ttf'), isNull);
  });

  test('a file the app does not open refuses the whole record, '
      'from Lychnion too', () {
    for (final publisher in ['lychnion', 'jp.city.test']) {
      expect(
        recordFileProblem(
          _record('m', 'map', null, {
            'm.pmtiles': 10,
            'm.sites.sqlite': 10,
            'm.exe': 10,
          }, publisher: publisher),
        ),
        RecordFileProblem.unknownFile,
      );
      expect(
        recordFileProblem(
          _record('g', 'package', null, {
            'g.sqlite': 10,
            'g.sqlite-wal': 10,
          }, publisher: publisher),
        ),
        RecordFileProblem.unknownFile,
      );
    }
  });

  test('two files of one kind are refused', () {
    expect(
      recordFileProblem(
        _record('x', 'model', 'chat', {'a.gguf': 10, 'b.litertlm': 10}),
      ),
      RecordFileProblem.unknownFile,
    );
    expect(
      recordFileProblem(
        _record('m.contours', 'map', null, {
          'm.contours.pmtiles': 10,
          'm.contours.contours.pmtiles': 10,
        }),
      ),
      RecordFileProblem.unknownFile,
    );
  });

  test('a file over its cap is refused; at the cap it is accepted', () {
    PackageRecord guide(int size) =>
        _record('g', 'package', null, {'g.sqlite': size});
    expect(recordFileProblem(guide(FileCaps.guide)), isNull);
    expect(
      recordFileProblem(guide(FileCaps.guide + 1)),
      RecordFileProblem.tooLarge,
    );
    // Each kind has its own cap: a size fine for a base map is too large
    // for evacuation sites.
    expect(
      recordFileProblem(
        _record('m', 'map', null, {
          'm.pmtiles': FileCaps.sites + 1,
          'm.sites.sqlite': FileCaps.sites + 1,
        }),
      ),
      RecordFileProblem.tooLarge,
    );
    expect(
      recordFileProblem(
        _record('x', 'model', 'embed', {'a.gguf': FileCaps.embedModel + 1}),
      ),
      RecordFileProblem.tooLarge,
    );
    expect(
      recordFileProblem(
        _record('x', 'model', 'chat', {'a.gguf': FileCaps.embedModel + 1}),
      ),
      isNull,
    );
  });

  test('an unknown file counts before a size', () {
    expect(
      recordFileProblem(
        _record('g', 'package', null, {
          'g.sqlite': FileCaps.guide + 1,
          'g.txt': 1,
        }),
      ),
      RecordFileProblem.unknownFile,
    );
  });

  test('maps are not limited by publisher; models are', () {
    expect(mayPublishKind('jp.city.test', 'map'), isTrue);
    expect(mayPublishKind('jp.city.test', 'model'), isFalse);
    expect(
      recordFileProblem(
        _record('jp.city.map', 'map', null, {
          'jp.city.map.pmtiles': 10,
          'jp.city.map.contours.pmtiles': 10,
          'jp.city.map.sites.sqlite': 10,
          'jp.city.map.routes.bin': 10,
          'jp.city.map.inundation.mbtiles': 10,
        }, publisher: 'jp.city.test'),
      ),
      isNull,
    );
  });
}
