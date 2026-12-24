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
    for (final h in sameAnimal([q, ?ja], r.search(ja ?? q, minScore: 0)))
      h.passage.source.id,
  ];

  test('animals are recognised, also in English', () {
    expect(animalsIn('ヘビにかまれたら？'), {'snake'});
    expect(animalsIn('How do I treat a snake bite?'), {'snake'});
    expect(animalsIn('マダニに刺されたら？'), {'tick'});
    expect(animalsIn('A wasp stung me'), {'bee'});
    expect(animalsIn('いまだに余震がある。くまなく探した。'), isEmpty);
    expect(animalsIn('津波が来たら？'), isEmpty);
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
    final all = r.search('津波が来たらどこへ逃げる？');
    expect(sameAnimal(['津波が来たらどこへ逃げる？'], all), all);
  });

  group('other hazards', () {
    final every = {for (final p in r.package.passages) p.source.id};
    Set<String> sources(String q) {
      final lines = r.package.alerts.where((a) => a.matches(q)).toList();
      final keep = sameHazard([q], lines);
      return {
        for (final p in r.package.passages)
          if (keep == null || keep(p)) p.source.id,
      };
    }

    test('thunder: no volcano, earthquake, tsunami or bear pages', () {
      for (final q in ['山で雷が鳴ってきたら？', 'Thunder in the mountains?']) {
        final kept = sources(q);
        expect(
          kept,
          containsAll([
            'jma-kaminari-higai',
            'gov-online-yama',
            'kantei-sonae',
          ]),
        );
        for (final other in [
          'jma-funka-sokuho',
          'jma-kazan-level',
          'kantei-funka',
          'kantei-jishin',
          'kantei-tsunami',
          'gov-online-kuma',
        ]) {
          expect(kept, isNot(contains(other)), reason: q);
        }
      }
    });

    test('a hazard the question names as well stays', () {
      expect(
        sources('Thunder after a volcanic eruption?'),
        containsAll(['jma-kaminari-higai', 'jma-funka-sokuho']),
      );
      // The tsunami line is about shaking too.
      expect(
        sources('Strong shaking near the sea: what should I do?'),
        containsAll(['kantei-jishin', 'kantei-tsunami']),
      );
    });

    test('a hazard described without its name stays', () {
      for (final q in [
        'Lightning over Sakurajima and ash and rocks are falling: what now?',
        'Lightning in the ash cloud, rocks are falling on the crater trail.',
        '雷が光り、灰が降ってきた。',
      ]) {
        expect(sources(q), contains('jma-funka-sokuho'), reason: q);
      }
    });

    test('English words count from their start', () {
      expect(hazardsIn('A flash of lightning'), {'lightning'});
      expect(hazardsIn('Snowdonia hiking guide'), isEmpty);
      expect(hazardsIn('Heavy snowfall and aftershocks'), {
        'snow',
        'earthquake',
      });
    });

    test(
      'without a safety line, or with one that names no hazard: all stay',
      () {
        expect(sources('噴火速報が出たら？'), every);
        expect(sources('山で道に迷ったら？'), every);
      },
    );
  });
}
