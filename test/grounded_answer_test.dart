import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/hybrid_retriever.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/knowledge/safety_line_ids.dart';
import 'package:lychnion/llm/local_embedder.dart';
import 'package:lychnion/llm/local_llm.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_llm.dart';

void main() {
  final pkg = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');
  final passage = pkg.passages.first;

  GroundedAnswer answer(String q, String text) => GroundedAnswer(q)
    ..hits = [Hit(passage, 1)]
    ..text = text;

  test('the translation is told what a cold and a hot person are', () async {
    const plain =
        "Translate the user's question into natural Japanese. "
        'Reply with the Japanese question only, nothing else.';
    Future<String> told(String q) async {
      final llm = FakeLlm(['赤ちゃんの体が冷たい', 'OK [1]']);
      final a = GroundedAnswer(q);
      await GroundedAnswerer(llm, pkg).answer(a, () {});
      expect(a.searchQuery, '赤ちゃんの体が冷たい', reason: q);
      return llm.instructions.first;
    }

    const cold = '"cold" is 冷たい or 寒い';
    const hot = '"hot" is 暑い';
    expect(
      await told('My baby is Cold'),
      allOf(contains(cold), isNot(contains(hot))),
    );
    expect(
      await told('dad is hot'),
      allOf(contains(hot), isNot(contains(cold))),
    );
    expect(
      await told('grandpa was hot, now he is chilled'),
      allOf(contains(hot), contains(cold)),
    );
    expect(await told('the baby gets colder'), contains(cold));
    expect(
      await told('he gets hotter and hotter'),
      allOf(contains(hot), contains('someone in danger')),
    );
    // Other questions, and other languages, are translated as before.
    for (final q in ['is there a hotline', 'what do I pack', '宝宝很冷怎么办']) {
      expect(await told(q), plain, reason: q);
    }
  });

  test('detects answers that admit a gap', () {
    expect(
      answer('クマ', '具体的な対処方法についての記述は資料にありませんが、[2]。').admitsGap,
      isFalse,
      reason: '[2] does not exist, so the answer is not grounded',
    );
    expect(answer('クマ', '具体的な対処方法についての記述は資料にありません [1]。').admitsGap, isTrue);
    expect(
      answer('登山', 'スマホの電波がない場合の具体的な対処法についての記載はありません [1]。').admitsGap,
      isTrue,
    );
    expect(
      answer('bear', 'The sources do not mention what to do [1].').admitsGap,
      isTrue,
    );
    expect(answer('避難所', '具体的なリストは記載されていません [1]。').admitsGap, isTrue);
    expect(answer('地震', '丈夫な机の下などに隠れる [1]。').admitsGap, isFalse);
  });

  test('language of the question', () {
    expect(questionLanguage('津波は一回だけですか？'), 'ja');
    expect(questionLanguage('Is a tsunami only one wave?'), 'en');
  });

  group('a prompt too long for the model', () {
    const q = '海の近くで強い揺れを感じました。津波警報を待ちますか？';

    Future<(GroundedAnswer, FakeLlm)> ask(int? maxPrompt) async {
      final llm = FakeLlm(['津波は何度も来ます [1]。'], maxPrompt);
      final a = GroundedAnswer(q, lang: 'ja');
      await GroundedAnswerer(llm, pkg).answer(a, () {});
      return (a, llm);
    }

    test('is asked again with one passage fewer, until it fits', () async {
      final (all, llm) = await ask(null);
      final full = llm.prompt!.length;
      expect(all.hits.length, greaterThan(2));
      final (one, _) = await ask(full - 1);
      expect(one.hits, hasLength(all.hits.length - 1));
      final (two, again) = await ask(full - all.hits.last.passage.text.length);
      expect(two.hits.length, lessThan(all.hits.length));
      expect(again.instructions, hasLength(again.prompts.length));
      for (final h in two.hits) {
        expect(again.prompt, contains(h.passage.text));
      }
      for (final h in all.hits) {
        if (two.hits.any((t) => t.passage.id == h.passage.id)) continue;
        expect(again.prompt, isNot(contains(h.passage.text)));
      }
      expect(two.isGrounded, isTrue);
    });

    group('drops', () {
      // Four passages of about the same length.
      final byLength = [...pkg.passages]
        ..sort((a, b) => a.text.length.compareTo(b.text.length));
      final alike = byLength.sublist(byLength.length ~/ 2).take(4).toList();
      List<Hit> hits(List<double> scores) => [
        for (final (i, s) in scores.indexed) Hit(alike[i], s),
      ];
      List<int> left(List<Hit>? less) => [
        for (final h in less!) alike.indexOf(h.passage),
      ];

      test('the lowest score, wherever it stands', () {
        // The last one can be the best match (see arrange).
        expect(left(GroundedAnswerer.fewer(hits([2, 1, 3, 9]))), [0, 2, 3]);
      });

      test('the page of a safety line only when nothing else is left', () {
        final h = hits([1, 5, 6]);
        final lead = [alike[0].id];
        expect(left(GroundedAnswerer.fewer(h, leading: lead)), [0, 2]);
        expect(
          left(
            GroundedAnswerer.fewer(
              hits([1, 5]),
              leading: [alike[0].id, alike[1].id],
            ),
          ),
          [1],
        );
      });

      test('the pages of a second search before the others', () {
        // Their scores say nothing about the question.
        final h = hits([1, 9, 8]);
        final added = {alike[1].id, alike[2].id};
        expect(left(GroundedAnswerer.fewer(h, added: added)), [0, 1]);
        expect(left(GroundedAnswerer.fewer(h.sublist(0, 2), added: added)), [
          0,
        ]);
      });

      test('pages on another danger after the others, before the lines', () {
        final h = hits([1, 2, 9]);
        final lead = [alike[0].id], vital = {alike[1].id};
        final less = GroundedAnswerer.fewer(h, leading: lead, vital: vital)!;
        expect(left(less), [0, 1]);
        expect(
          left(GroundedAnswerer.fewer(less, leading: lead, vital: vital)),
          [0],
        );
      });

      test('never the only passage about the animal asked about', () {
        bool fits(Passage p) => p == alike[2];
        final h = hits([5, 6, 1]);
        expect(left(GroundedAnswerer.fewer(h, fits: fits)), [1, 2]);
        expect(left(GroundedAnswerer.fewer(h.sublist(1), fits: fits)), [2]);
        expect(GroundedAnswerer.fewer([h.last], fits: fits), isNull);
      });

      test('the closest in meaning after the others', () {
        // Few of the question's words, so a low score, but the best match.
        RankedHit h(int i, double score, double cosine) =>
            RankedHit(alike[i], score, cosine: cosine, keyword: 0);
        final h3 = [h(0, 3, .4), h(1, 2, .5), h(2, 1, .8)];
        expect(left(GroundedAnswerer.fewer(h3)), [0, 2]);
      });
    });

    test('a passage too long on its own is left out for the others', () async {
      final (all, llm) = await ask(null);
      int length(Hit h) => h.passage.text.length;
      final shortest = all.hits.reduce((a, b) => length(b) < length(a) ? b : a);
      final rest =
          llm.prompt!.length - all.hits.fold<int>(0, (n, h) => n + length(h));
      // Room for the shortest passage only.
      final (a, again) = await ask(rest + length(shortest));
      List<int> read(String prompt) => [
        for (final h in all.hits)
          if (prompt.contains(h.passage.text)) h.passage.id,
      ];
      final alone = [
        for (final p in again.prompts)
          if (read(p) case [final id]) id,
      ];
      expect(alone.length, greaterThan(1), reason: 'one was too long alone');
      expect(alone.first, isNot(shortest.passage.id));
      expect(alone.last, shortest.passage.id);
      expect([for (final h in a.hits) h.passage.id], [shortest.passage.id]);
      expect(a.text, isNotEmpty);
      expect(again.prompts.length, lessThanOrEqualTo(10));
    });

    test('fails when the question is too long for the search', () async {
      final llm = FakeLlm(['x']);
      final a = GroundedAnswer(q, lang: 'ja');
      final hybrid = HybridRetriever(pkg, _FakeEmbedder(tooLong: true))
        ..useVectors([
          for (final _ in pkg.passages) [1],
        ]);
      await expectLater(
        GroundedAnswerer(llm, pkg, hybrid: hybrid).answer(a, () {}),
        throwsA(isA<PromptTooLong>()),
      );
      expect(a.text, isEmpty);
      expect(a.alerts, isNotEmpty, reason: 'the safety lines still show');
      expect(llm.prompts, isEmpty);
    });

    test('fails when even one passage does not fit', () async {
      final llm = FakeLlm(['x'], 1);
      final a = GroundedAnswer(q, lang: 'ja');
      await expectLater(
        GroundedAnswerer(llm, pkg).answer(a, () {}),
        throwsA(isA<PromptTooLong>()),
      );
      expect(a.hits, hasLength(1));
      expect(a.text, isEmpty);
    });
  });

  group('GroundedAnswerer when the sources do not answer', () {
    test('nothing found: the model is not asked to guess', () async {
      final llm = FakeLlm();
      final a = GroundedAnswer('ピアノの調律', lang: 'ja');
      await GroundedAnswerer(llm, pkg).answer(a, () {});
      expect(a.hits, isEmpty);
      expect(a.text, AnswerTexts.of('ja').noSource);
      expect(a.isGrounded, isFalse);
      expect(llm.prompts, isEmpty);
    });

    test(
      'related but no answer: shown as no answer, nothing generated',
      () async {
        final llm = FakeLlm(['いいえ']);
        final a = GroundedAnswer('津波は一回だけですか？', lang: 'ja');
        await GroundedAnswerer(llm, pkg, checkRelevance: true).answer(a, () {});
        expect(a.hits, isNotEmpty);
        expect(a.relatedOnly, isTrue);
        expect(a.text, AnswerTexts.of('ja').noSource);
        expect(llm.prompts, hasLength(1), reason: 'only the yes/no check');
      },
    );

    test('the relevance check says yes: the answer is written', () async {
      final llm = FakeLlm(['はい', '津波は何度も来ます [1]。']);
      final a = GroundedAnswer('津波は一回だけですか？', lang: 'ja');
      await GroundedAnswerer(llm, pkg, checkRelevance: true).answer(a, () {});
      expect(a.judgedRelevant, isTrue);
      expect(a.text, '津波は何度も来ます [1]。');
      expect(a.isGrounded, isTrue);
      expect(llm.prompts, hasLength(2));
    });

    test('English without a search model: searched in Japanese', () async {
      final llm = FakeLlm(['津波は一回だけですか？', 'Tsunamis come again [1].']);
      final a = GroundedAnswer('Is a tsunami only one wave?');
      await GroundedAnswerer(llm, pkg).answer(a, () {});
      expect(a.lang, 'en');
      expect(a.searchQuery, '津波は一回だけですか？');
      expect(a.hits, isNotEmpty);
      expect(a.text, 'Tsunamis come again [1].');
    });

    test('an empty translation: the question is searched as it is', () async {
      final llm = FakeLlm(['  ']);
      final a = GroundedAnswer('Is a tsunami only one wave?');
      await GroundedAnswerer(llm, pkg).answer(a, () {});
      expect(a.searchQuery, isNull);
      expect(a.hits, isEmpty);
      expect(a.text, AnswerTexts.of('en').noSource);
      expect(llm.prompts, hasLength(1), reason: 'only the translation');
    });
  });

  // The app's own example question got the volcano page's advice below the
  // thunder lines: the search found that page and not the lightning one.
  group('the pages of the safety lines', () {
    final merged = KnowledgePackage.merge([
      pkg,
      KnowledgePackage.open('assets/packages/jp.outdoor.hiking.sqlite'),
    ]);

    /// Asks [q] with a search that finds [found] only, in that order.
    Future<GroundedAnswer> ask(String q, List<Passage> found) async {
      double sim(Passage p) {
        final i = found.indexWhere((f) => f.id == p.id);
        return i < 0 ? 0 : 0.9 - i / 100;
      }

      final hybrid = HybridRetriever(merged, _FakeEmbedder(), minCosine: 0.7)
        ..useVectors([
          for (final p in merged.passages) [sim(p)],
        ]);
      final a = GroundedAnswer(q);
      await GroundedAnswerer(
        FakeLlm(),
        merged,
        hybrid: hybrid,
      ).answer(a, () {});
      return a;
    }

    Passage of(String source) =>
        merged.passages.firstWhere((p) => p.source.id == source);
    List<String> sources(GroundedAnswer a) => [
      for (final h in a.hits) h.passage.source.id,
    ];

    test('every bundled safety line is found in its source', () {
      for (final file in ['jp.bousai.core', 'jp.outdoor.hiking']) {
        final p = KnowledgePackage.open('assets/packages/$file.sqlite');
        for (final line in p.alerts) {
          // Lines that tell to warm have no page, on purpose: older versions
          // of the app would use it for someone with heat stroke.
          expect(
            p.passageOf(line)?.source.id,
            warmingLines.contains(line.id) ? isNull : line.source.id,
            reason: line.id,
          );
        }
      }
    });

    test('come first, before pages about another hazard', () async {
      final a = await ask('Thunder in the mountains: what should I do?', [
        of('jma-funka-sokuho'),
        of('kantei-jishin'),
        of('gov-online-yama'),
        of('jma-sekiranun-sign'),
        of('jma-sekiranun-hinan'),
        of('jma-kaminari-higai'),
      ]);
      // The others fill all places, so the volcano page gets none.
      expect(sources(a), [
        'jma-kaminari-higai',
        'jma-sekiranun-hinan',
        'gov-online-yama',
        'jma-sekiranun-sign',
      ]);
    });

    test('lead in keyword search too', () async {
      final a = GroundedAnswer('山で雷が鳴ってきたら？', lang: 'ja');
      await GroundedAnswerer(FakeLlm(), merged).answer(a, () {});
      expect(sources(a).take(2), ['jma-kaminari-higai', 'jma-sekiranun-hinan']);
      // 高い場所へ避難 is what the tsunami page says.
      final b = GroundedAnswer('雷のとき、すぐに高い場所へ避難する？', lang: 'ja');
      await GroundedAnswerer(FakeLlm(), merged).answer(b, () {});
      expect(sources(b), hasLength(4));
      expect(sources(b), isNot(contains('kantei-tsunami')));
    });

    test('leave free places to pages about another danger', () async {
      // Nothing here names a bee: its page must not get lost.
      final a = await ask(
        'I was stung during a thunderstorm and my throat is swelling',
        [of('rinya-hachi')],
      );
      expect(a.alerts, isNotEmpty);
      expect(sources(a).toSet(), {'rinya-hachi'});
    });

    test(
      'give the last place to a much better page on another danger',
      () async {
        final others = [
          of('jma-kaminari-higai'),
          of('jma-sekiranun-hinan'),
          of('jma-sekiranun-sign'),
          of('kantei-sonae'),
        ];
        final bee = of('rinya-hachi');
        const q = 'Thunder, and my throat is closing up';
        // One step of the list is 0.01; the margin is 0.03.
        final a = await ask(q, [bee, bee, bee, bee, bee, ...others]);
        expect(sources(a), hasLength(4));
        expect(sources(a).last, 'rinya-hachi');
        final b = await ask(q, [bee, bee, ...others]);
        expect(sources(b), hasLength(4));
        expect(sources(b), isNot(contains('rinya-hachi')));
      },
    );

    test('and in keyword search', () async {
      Future<List<String>> found(String q) async {
        final a = GroundedAnswer(q, lang: 'ja');
        await GroundedAnswerer(FakeLlm(), merged).answer(a, () {});
        return sources(a);
      }

      // Signs of an avalanche without the word. One: the snow page has 1.13
      // times the score of the best thunder page. Two: more than 1.2 times.
      expect(
        await found('雷が鳴っています。０度以下の気温が続きます。'),
        isNot(contains('kantei-setsugai')),
      );
      final b = await found('雷が鳴っています。０度以下の気温が続き、斜面が平らになっています。');
      expect(b, hasLength(4));
      expect(b.last, 'kantei-setsugai');
    });

    test('leave room for the animal ranked below other pages', () async {
      final a = await ask('雷が鳴る山でクマに出会ったら？', [
        of('jma-sekiranun-sign'),
        for (final p in merged.passages)
          if (p.source.id == 'kantei-sonae') p,
        of('gov-online-kuma'),
      ]);
      expect(sources(a), contains('gov-online-kuma'));
    });

    test('are no answer about an animal with no page', () async {
      final a = await ask('A snake bit me and there is thunder', [
        of('jma-kaminari-higai'),
        of('jma-sekiranun-hinan'),
      ]);
      expect(a.alerts, isNotEmpty);
      expect(a.hits, isEmpty);
      expect(a.text, AnswerTexts.of('en').noSource);
    });

    test('are used next to the animal the question names', () async {
      final a = await ask('雷が鳴る山でクマに出会ったら？', [
        of('gov-online-kuma'),
        of('jma-kaminari-higai'),
        of('kantei-sonae'),
      ]);
      expect(
        sources(a),
        containsAll(['gov-online-kuma', 'jma-kaminari-higai']),
      );
      expect(sources(a), isNot(contains('kantei-sonae')));
    });

    test('do not lead when they are not similar enough', () async {
      // "sea" and "shak" match the tsunami line by accident.
      final a = await ask(
        'My friend fell into the sea and is shaking. How do I warm them up?',
        [of('kantei-sonae')],
      );
      expect(a.alerts.map((l) => l.id), [
        'tsunami-go-high',
        'hypothermia-wrap-up',
      ]);
      expect(sources(a), ['kantei-sonae']);
    });

    test('do not lead for another animal', () async {
      // "unbearable" and "see " match the bear line by accident.
      final a = await ask(
        'My tick bite pain is unbearable, should I see a doctor?',
        [
          merged.passageOf(
            merged.alerts.firstWhere((l) => l.id == 'bear-move-slowly'),
          )!,
          of('rinya-dani'),
          of('mhlw-sfts-qa'),
        ],
      );
      expect(a.alerts.map((l) => l.id), ['bear-move-slowly']);
      expect(sources(a), ['rinya-dani', 'mhlw-sfts-qa']);
    });

    test('take at most half the places', () async {
      final a = await ask('An earthquake at the beach, and I hear thunder', [
        for (final p in merged.passages)
          if (p.source.id == 'kantei-sonae') p,
        for (final line in merged.alerts) ?merged.passageOf(line),
      ]);
      expect(a.alerts, hasLength(3));
      final lines = {for (final line in a.alerts) merged.passageOf(line)!.id};
      expect(a.hits, hasLength(4));
      final ids = [for (final h in a.hits) h.passage.id];
      expect(ids.take(2), everyElement(isIn(lines)));
      // The third line's page has to earn its place like any other.
      expect(ids.skip(2), everyElement(isNot(isIn(lines))));
    });

    test("another publisher's page with the same source id does not lead", () {
      final foreign = KnowledgePackage.open(
        'assets/packages/jp.outdoor.hiking.sqlite',
      );
      final both = KnowledgePackage.merge([foreign.withoutAlerts(), merged]);
      final line = merged.alerts.firstWhere((a) => a.id.startsWith('thunder'));
      expect(both.passageOf(line)!.source, same(line.source));
    });

    test('do not make an answer when the search finds nothing', () async {
      final a = await ask('Is lightning in this film real?', []);
      expect(a.alerts, isNotEmpty);
      expect(a.hits, isEmpty);
      expect(a.text, AnswerTexts.of('en').noSource);
    });

    test(
      'without a line, places the animal check empties stay empty',
      () async {
        final bear = [
          for (final p in merged.passages)
            if (p.source.id == 'gov-online-kuma') p,
        ];
        final a = await ask('What do bears eat?', [
          ...bear.take(3),
          of('kantei-sonae'),
          ...bear.skip(3),
        ]);
        expect(a.alerts, isEmpty);
        expect(a.hits.map((h) => h.passage.id), [
          for (final p in bear.take(3)) p.id,
        ]);
      },
    );

    test('are not used for questions without a safety line', () async {
      final a = await ask('What should I do after an eruption alert?', [
        of('jma-funka-sokuho'),
        of('kantei-jishin'),
      ]);
      expect(sources(a), ['jma-funka-sokuho', 'kantei-jishin']);
    });
  });
}

/// Every question has the vector [1]: a passage's vector is its similarity.
class _FakeEmbedder implements LocalEmbedder {
  _FakeEmbedder({this.tooLong = false});

  /// Refuses every question, like the search model does with a long one.
  final bool tooLong;

  @override
  String modelName = 'fake.gguf';

  @override
  Future<List<double>> query(String text) async =>
      tooLong ? throw const PromptTooLong('test') : [1];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
