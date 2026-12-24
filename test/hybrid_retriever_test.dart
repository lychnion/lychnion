import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/hybrid_retriever.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/llm/local_embedder.dart';

/// Returns a fixed query vector for every question.
class _FakeEmbedder implements LocalEmbedder {
  _FakeEmbedder(this.queryVector);
  final List<double> queryVector;

  @override
  String modelName = 'fake.gguf';

  @override
  Future<List<double>> query(String text) async => queryVector;

  /// How often passages were embedded.
  int runs = 0;

  @override
  Future<List<List<double>>> documents(List<String> texts) async {
    runs++;
    return [for (final _ in texts) queryVector];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A unit vector with [c] as its similarity to (1, 0).
List<double> _at(double c) => [c, sqrt(1 - c * c)];

/// The ids of the passages under one heading, from the passage at [first] on.
List<int> _section(KnowledgePackage pkg, int first) {
  final p = pkg.passages[first];
  return [
    for (final q in pkg.passages.skip(first))
      if (q.source.id == p.source.id && q.heading == p.heading) q.id,
  ];
}

void main() {
  // lychnion/lychnion#85: English questions are compared with the English
  // text where the package has one.
  group('English text', () {
    final pkg = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');
    final water = pkg.passages.indexWhere(
      (p) => p.source.id == 'kantei-sonae' && p.heading == '備蓄しておきたいもの',
    );

    // The rest of its section comes along (see 'section fill').
    final section = _section(pkg, water);

    HybridRetriever retriever({required bool english}) {
      final r = HybridRetriever(pkg, _FakeEmbedder([1, 0]), minCosine: 0.70);
      r.useVectors(
        [
          for (var i = 0; i < pkg.passages.length; i++)
            i == water ? _at(0.674) : _at(0),
        ],
        {
          if (english)
            'en': [
              for (var i = 0; i < pkg.passages.length; i++)
                i == water ? _at(0.724) : null,
            ],
        },
      );
      return r;
    }

    test('an English question finds the passage by its English text', () async {
      expect(pkg.passages[water].texts.containsKey('en'), isTrue);
      expect(section, hasLength(2)); // the amounts, and the whole list
      final hits = await retriever(english: true)
          .search('How much water for three days?', lang: 'en');
      expect([for (final h in hits) h.passage.id], section);
      expect(hits.first.cosine, closeTo(0.724, 0.001));
    });

    test('across languages it needs 0.68, as before', () async {
      final hits = await retriever(english: false)
          .search('How much water for three days?', lang: 'en');
      expect(hits, isEmpty); // 0.674 + 0.02 < 0.70
    });

    test('a Japanese question reads only the Japanese text', () async {
      final hits = await retriever(english: true)
          .search('飲み水は3日分でどれくらい？', lang: 'ja');
      expect(hits, isEmpty);
    });

    test(
      'across languages 0.68 still passes, and counts when better',
      () async {
        final r = HybridRetriever(pkg, _FakeEmbedder([1, 0]), minCosine: 0.70)
          ..useVectors(
            [
              for (var i = 0; i < pkg.passages.length; i++)
                i == water ? _at(0.682) : _at(0),
            ],
            {
              'en': [
                for (var i = 0; i < pkg.passages.length; i++)
                  i == water ? _at(0.60) : null,
              ],
            },
          );
        final hits = await r.search('How much water?', lang: 'en');
        expect([for (final h in hits) h.passage.id], section);
        expect(hits.first.cosine, closeTo(0.702, 0.001));
      },
    );
  });

  // The vectors come from the package (lychnion-data/tool/add_vectors.py):
  // `<model>` for the main texts, `<model>@en` for the English texts.
  group('shipped vectors', () {
    List<List<double>> all(KnowledgePackage p, List<double> v) => [
      for (final _ in p.passages) v,
    ];

    test('index() uses the English vectors a package ships', () async {
      final pkg = KnowledgePackage.open(
        'assets/packages/jp.bousai.core.sqlite',
      );
      final water = pkg.passages.indexWhere(
        (p) => p.source.id == 'kantei-sonae' && p.heading == '備蓄しておきたいもの',
      );
      pkg.vectors['fake.gguf'] = [
        for (var i = 0; i < pkg.passages.length; i++)
          i == water ? _at(0.674) : _at(0),
      ];
      pkg.vectors['fake.gguf@en'] = [
        for (var i = 0; i < pkg.passages.length; i++)
          i == water ? _at(0.724) : _at(0),
      ];
      final r = HybridRetriever(pkg, _FakeEmbedder([1, 0]), minCosine: 0.70);
      await r.index();
      final hits = await r.search('How much water?', lang: 'en');
      expect([for (final h in hits) h.passage.id], _section(pkg, water));
    });

    test('a merged package keeps them where one package has them', () async {
      final core = KnowledgePackage.open(
        'assets/packages/jp.bousai.core.sqlite',
      );
      final hiking = KnowledgePackage.open(
        'assets/packages/jp.outdoor.hiking.sqlite',
      );
      core.vectors['fake.gguf'] = all(core, _at(0));
      core.vectors['fake.gguf@en'] = all(core, _at(0));
      core.vectors['fake.gguf@en']![0] = _at(0.724);
      hiking.vectors['fake.gguf'] = all(hiking, _at(0));
      // Only the main vector, close to the question across languages.
      hiking.vectors['fake.gguf']![0] = _at(0.682);
      hiking.vectors.remove('fake.gguf@en');
      final merged = KnowledgePackage.merge([core, hiking]);
      final n = merged.passages.length;
      expect(merged.vectors['fake.gguf@en'], hasLength(n));
      expect(merged.vectors['fake.gguf@en']![core.passages.length], isEmpty);
      final r = HybridRetriever(merged, _FakeEmbedder([1, 0]), minCosine: 0.70);
      await r.index();
      final hits = await r.search('Water and hiking?', lang: 'en');
      expect(
        [for (final h in hits) h.passage.id],
        containsAll([
          merged.passages[0].id,
          merged.passages[core.passages.length].id,
        ]),
      );
    });
  });

  // Vectors the app makes itself (a package that ships none).
  group('vectors cache', () {
    const longVersion = '2026.12.2+2026.12.2+2026.11.10+2026.11.10';

    test('a short name stays readable, for lychnion-data/tool', () {
      expect(
        vectorCacheName('jp.a+intl.b', '2026.11.4+2026.11.1', 'm.gguf@en'),
        'jp.a+intl.b-2026.11.4+2026.11.1-m.gguf@en.vectors.json',
      );
    });

    test('a name of 255 bytes stays, a longer one is hashed', () {
      final fits = 'a' * (255 - '-1-m.vectors.json'.length);
      expect(vectorCacheName(fits, '1', 'm'), '$fits-1-m.vectors.json');
      final hashed = vectorCacheName('${fits}a', '1', 'm');
      expect(hashed, matches(r'^sha256-[0-9a-f]{64}\.vectors\.json$'));
      // Bytes count, not characters.
      expect(vectorCacheName('あ' * 90, '1', 'm'), startsWith('sha256-'));
    });

    test('hashed names differ by packages, versions and model', () {
      final id = 'jp.example.guide+' * 20;
      final names = {
        vectorCacheName(id, longVersion, 'm.gguf'),
        vectorCacheName('${id}x', longVersion, 'm.gguf'),
        vectorCacheName(id, '${longVersion}1', 'm.gguf'),
        vectorCacheName(id, longVersion, 'm.gguf@en'),
      };
      expect(names, hasLength(4));
      expect(names.first, vectorCacheName(id, longVersion, 'm.gguf'));
    });

    group('on disk', () {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      late Directory dir;
      setUp(() {
        dir = Directory.systemTemp.createTempSync('vectors-cache');
        messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
      });
      tearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        dir.deleteSync(recursive: true);
      });

      /// [n] guides that ship no vectors.
      KnowledgePackage guides(int n) => KnowledgePackage.merge([
        for (var i = 0; i < n; i++)
          KnowledgePackage.open('assets/packages/intl.firstaid.basics.sqlite')
            ..vectors.clear(),
      ]);

      test('many guides: embedded once, then read from the cache', () async {
        final pkg = guides(12);
        final plain = '${pkg.id}-${pkg.version}-fake.gguf.vectors.json';
        expect(utf8.encode(plain).length, greaterThan(255));
        final embedder = _FakeEmbedder([1, 0]);
        await HybridRetriever(pkg, embedder).index();
        expect(embedder.runs, 1);
        expect(Directory('${dir.path}/packages').listSync(), hasLength(1));
        await HybridRetriever(pkg, embedder).index();
        expect(embedder.runs, 1);
      });

      test('a cache that cannot be written does not stop the app', () async {
        final pkg = guides(1);
        // A folder stands where the cache file should go.
        final name = vectorCacheName(pkg.id, pkg.version, 'fake.gguf');
        Directory('${dir.path}/packages/$name').createSync(recursive: true);
        final r = HybridRetriever(pkg, _FakeEmbedder([1, 0]));
        await r.index();
        expect(await r.search('出血を止めるには？', lang: 'ja'), isNotEmpty);
      });

      test('nor does a folder that cannot be made', () async {
        // A file stands where the folder should go.
        File('${dir.path}/packages').writeAsStringSync('');
        final r = HybridRetriever(guides(1), _FakeEmbedder([1, 0]));
        await r.index();
        expect(await r.search('出血を止めるには？', lang: 'ja'), isNotEmpty);
      });
    });
  });

  // lychnion/lychnion#85: a passing passage brings the rest of its section.
  group('section fill', () {
    final pkg = KnowledgePackage.open(
      'assets/packages/intl.firstaid.basics.sqlite',
    );
    final co = [
      for (var i = 0; i < pkg.passages.length; i++)
        if (pkg.passages[i].heading == '一酸化炭素中毒') i,
    ];
    final first = co.first;
    test('the test section is one run of passages', () {
      expect(co, [for (var i = 0; i < co.length; i++) first + i]);
    });

    HybridRetriever retriever(double best) {
      final r = HybridRetriever(pkg, _FakeEmbedder([1, 0]), minCosine: 0.70);
      r.useVectors([
        for (var i = 0; i < pkg.passages.length; i++)
          i == first + 1
              ? _at(best)
              : co.contains(i)
              ? _at(0.69 - 0.001 * i)
              // The passage before the section scores higher than the
              // section's own passages, but is not part of it.
              : i == first - 1
              ? _at(0.695)
              : _at(0),
      ]);
      return r;
    }

    test('fills free places with the same section only', () async {
      expect(co.length, greaterThanOrEqualTo(3));
      expect(pkg.passages[first - 1].heading, isNot('一酸化炭素中毒'));
      final hits = await retriever(0.704).search('テントで頭痛と吐き気', lang: 'ja');
      expect(hits.first.passage.id, pkg.passages[first + 1].id);
      expect(hits.length, min(4, co.length));
      for (final h in hits) {
        expect(h.passage.heading, '一酸化炭素中毒');
      }
    });

    test('keeps the limit', () async {
      final hits = await retriever(0.704)
          .search('テントで頭痛と吐き気', lang: 'ja', limit: 2);
      expect(hits.length, 2);
    });

    test('adds nothing when no passage passes', () async {
      final hits = await retriever(0.69).search('テントで頭痛と吐き気', lang: 'ja');
      expect(hits, isEmpty);
    });
  });
}
