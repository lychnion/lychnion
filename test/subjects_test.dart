import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/knowledge/subjects.dart';

void main() {
  final r = Retriever(
    KnowledgePackage.merge([
      KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite'),
      KnowledgePackage.open('assets/packages/jp.outdoor.hiking.sqlite'),
    ]),
  );
  List<String> kept(String q, [String? ja]) => [
    for (final h in r.search(ja ?? q, minScore: 0, keep: sameAnimal([q, ?ja])))
      h.passage.source.id,
  ];

  test('animals are recognised, also in English', () {
    expect(animalsIn('ヘビにかまれたら？'), {'snake'});
    expect(animalsIn('How do I treat a snake bite?'), {'snake'});
    expect(animalsIn('マダニに刺されたら？'), {'tick'});
    expect(animalsIn('A wasp stung me'), {'bee'});
    expect(animalsIn('いまだに余震がある。くまなく探した。'), isEmpty);
    expect(animalsIn('津波が来たら？'), isEmpty);
    expect(animalsIn('熊本で地震が起きたらどうする？'), isEmpty);
  });

  test('a snake bite gets no tick advice', () {
    // The search finds the tick page (咬 in ダニ刺咬) ...
    expect(r.search('ヘビにかまれたらどうする？', minScore: 0), isNotEmpty);
    // ... but nothing about snakes is left, so the answer is "no source".
    expect(kept('ヘビにかまれたらどうする？'), isEmpty);
    expect(kept('How do I treat a snake bite?', 'ヘビにかまれた場合の治療法は？'), isEmpty);
  });

  test('passages about the asked animal stay', () {
    expect(kept('マダニに刺されたら？'), isNotEmpty);
    expect(
      kept('マダニに刺されたら？'),
      everyElement(isIn(['mhlw-sfts-qa', 'rinya-dani'])),
    );
    expect(kept('山でクマに出会ったら？'), contains('gov-online-kuma'));
    expect(kept('スズメバチに刺されないためには？'), contains('rinya-hachi'));
  });

  test('questions about no animal keep everything', () {
    expect(r.package.passages.every(sameAnimal(['津波が来たらどこへ逃げる？'])), isTrue);
  });

  group('other dangers', () {
    final every = {for (final p in r.package.passages) p.source.id};
    Set<String> others(String q) {
      final lines = r.package.alerts.where((a) => a.matches(q)).toList();
      return {
        for (final p in r.package.passages.where(otherDanger([q], lines)))
          p.source.id,
      };
    }

    test('thunder: the volcano, earthquake, tsunami and bear pages', () {
      for (final q in ['山で雷が鳴ってきたら？', 'Thunder in the mountains?']) {
        expect(
          others(q),
          containsAll([
            'jma-funka-sokuho',
            'jma-kazan-level',
            'kantei-funka',
            'kantei-jishin',
            'kantei-tsunami',
            'gov-online-kuma',
          ]),
          reason: q,
        );
        for (final fits in [
          'jma-kaminari-higai',
          'gov-online-yama',
          'kantei-sonae',
        ]) {
          expect(others(q), isNot(contains(fits)), reason: q);
        }
      }
    });

    test('not one the question or its line names as well', () {
      expect(
        others('Thunder after a volcanic eruption?'),
        isNot(contains('jma-funka-sokuho')),
      );
      // The tsunami line is about shaking too.
      expect(
        others('Strong shaking near the sea: what should I do?'),
        isNot(contains('kantei-jishin')),
      );
    });

    test('a sting or bite may be from any animal that does that', () {
      for (final q in [
        '雷雨の中、何かに刺されて腫れてきた',
        'Thunder, and something stung me',
      ]) {
        expect(others(q), isNot(contains('rinya-hachi')), reason: q);
        expect(others(q), isNot(contains('rinya-dani')), reason: q);
        expect(others(q), contains('gov-online-kuma'), reason: q);
      }
      expect(
        others("I'm a bit scared of the thunder"),
        contains('rinya-hachi'),
      );
    });

    test('hazards are recognised by what people see', () {
      for (final q in [
        'Ash and rocks are falling',
        'Ashfall on the crater trail',
        '灰も降ってきた',
        '軽石が降ってきた',
      ]) {
        expect(hazardsIn(q), {'eruption'}, reason: q);
      }
      expect(hazardsIn('The ground shook'), {'earthquake'});
      expect(hazardsIn('地面が動き、家具が倒れた'), {'earthquake'});
      expect(hazardsIn('We are snowed in'), {'snow'});
      expect(hazardsIn('なだれに巻き込まれた'), {'snow'});
      expect(hazardsIn('海岸で潮が急に引いていった'), {'tsunami'});
      expect(hazardsIn('The water is suddenly pulling far back'), {'tsunami'});
      expect(hazardsIn('A flash of lightning'), {'lightning'});
      expect(hazardsIn('Snowdonia hiking guide'), isEmpty);
    });

    test('none without a safety line, or when no danger is named', () {
      expect(every, isNotEmpty);
      expect(others('噴火速報が出たら？'), isEmpty);
      expect(others('山で道に迷ったら？'), isEmpty);
    });
  });

  group('arrange', () {
    final ps = r.package.passages;
    List<int> run(
      List<(int, double)> ranked, {
      List<int> leading = const [],
      Set<int> other = const {},
      int limit = 4,
    }) => [
      for (final h in arrange(
        [for (final (i, score) in ranked) Hit(ps[i], score)],
        limit,
        leading: [for (final i in leading) ps[i].id],
        other: (p) => other.contains(ps.indexOf(p)),
        clearlyBetter: (a, b) => a.score > b.score + 2,
      ))
        ps.indexOf(h.passage),
    ];

    test('other dangers come last, in free places', () {
      expect(run([(0, 9), (1, 8), (2, 7)], other: {0}), [1, 2, 0]);
      expect(run([(0, 9), (1, 8)], other: {0, 1}), [0, 1]);
    });

    test('and are left out when the others fill all places', () {
      expect(run([(0, 9), (1, 8), (2, 7), (3, 7), (4, 7)], other: {0}), [
        1,
        2,
        3,
        4,
      ]);
    });

    test('but a clearly better one keeps the last place', () {
      expect(run([(0, 20), (1, 8), (2, 7), (3, 7), (4, 7)], other: {0}), [
        1,
        2,
        3,
        0,
      ]);
    });

    test('better than the pages shown above it is enough', () {
      // Ranked by more than the score compared here.
      expect(run([(0, 20), (1, 8), (2, 7), (3, 7), (4, 19)], other: {0}), [
        1,
        2,
        3,
        0,
      ]);
    });

    test('leading ones only when found, at most half the places', () {
      expect(
        run([(0, 9), (1, 8), (2, 7), (3, 6), (4, 5)], leading: [9, 4, 3, 2]),
        [4, 3, 0, 1],
      );
    });
  });
}
