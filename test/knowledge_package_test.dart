import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/bundled_packages.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';

void main() {
  final core = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');

  final all = KnowledgePackage.merge([
    for (final id in bundledPackages)
      KnowledgePackage.open('assets/packages/$id.sqlite'),
  ]);

  test('one package merges to itself', () {
    expect(KnowledgePackage.merge([core]), same(core));
    expect(core.parts.single.id, 'jp.bousai.core');
  });

  test('merged packages are searched together with unique passage ids', () {
    final both = KnowledgePackage.merge([core, core]);
    expect(both.passages.length, core.passages.length * 2);
    expect(both.passages.map((p) => p.id).toSet().length, both.passages.length);
    expect(both.alerts.length, core.alerts.length * 2);
    expect(
      [for (final p in both.parts) p.id],
      ['jp.bousai.core', 'jp.bousai.core'],
    );
    expect(both.id, 'jp.bousai.core+jp.bousai.core');
    // Synonyms are merged without repeats.
    expect(both.synonyms['クマ'], core.synonyms['クマ']);
    // Shipped vectors stay usable: one per passage, in passage order.
    for (final e in core.vectors.entries) {
      expect(both.vectors[e.key]!.length, both.passages.length);
    }
    final hits = Retriever(both).search('津波が来たらどこへ逃げる？');
    expect(hits, isNotEmpty);
  });

  test('carbon monoxide safety lines come before heat stroke', () {
    const order = [
      'carbon-monoxide-fresh-air',
      'carbon-monoxide-no-response',
      'heatstroke-call-ambulance',
    ];
    expect([
      for (final a in core.alerts)
        if (order.contains(a.id)) a.id,
    ], order);
    // Also with every bundled guide, as the app reads them.
    for (final q in [
      'ストーブの部屋が暑くて、人が倒れて反応がない',
      'It is hot in the room with the stove and he collapsed and is not '
          'responding',
    ]) {
      expect(
        [
          for (final a in all.alerts)
            if (a.matches(q)) a.id,
        ],
        order,
        reason: q,
      );
    }
  });

  // "Cool the body" can harm a person with hypothermia: core 2026.12.4
  // showed it for the word "hot" alone. The full list of questions is in
  // lychnion-data, tool/test_safety_lines.py.
  test('questions about people who are cold: no advice to cool the body', () {
    for (final q in [
      'he is cold and confused, should I give hot tea',
      'hypothermia, he won\'t wake up, hot bath?',
      'the heat is off and grandma is cold and confused',
      'she is ice cold and unconscious in front of the heater',
      'Hot chocolate for a confused person with hypothermia?',
      '低体温症の人を熱いお風呂に入れてもいい？意識がない',
      '冷えて意識がもうろうとしている人に熱いお茶を飲ませていい？',
      'エアコンが壊れた部屋で寒くて母の意識がない',
    ]) {
      expect(
        [
          for (final a in all.alerts)
            if (a.matches(q)) a.id,
        ],
        isNot(contains('heatstroke-call-ambulance')),
        reason: q,
      );
    }
    // The line still shows for heat stroke.
    for (final q in ['熱中症で意識がない', 'Heat stroke, he collapsed']) {
      expect(
        [
          for (final a in all.alerts)
            if (a.matches(q)) a.id,
        ],
        contains('heatstroke-call-ambulance'),
        reason: q,
      );
    }
  });

  test('the line on people buried by an avalanche fires', () {
    List<String> alerts(String q) => [
      for (final a in core.alerts)
        if (a.matches(q)) a.id,
    ];
    for (final q in [
      '友人が雪崩に埋まった。どうすればいい？',
      'A friend was buried by an avalanche. What do we do first?',
    ]) {
      expect(alerts(q), ['avalanche-buried-dig-out'], reason: q);
    }
    for (final q in ['雪崩の前兆は？', 'What are the signs of an avalanche?']) {
      expect(alerts(q), isEmpty, reason: q);
    }
  });

  test('snow safety lines fire on the right questions', () {
    final snow = KnowledgePackage.open('assets/packages/jp.bousai.snow.sqlite');
    List<String> alerts(String q) => [
      for (final a in snow.alerts)
        if (a.matches(q)) a.id,
    ];
    for (final (q, id) in [
      ('車が雪で動けなくなったら？', 'snow-car-exhaust'),
      ('My car is stuck in the snow. What should I do?', 'snow-car-exhaust'),
      ('停電中に発電機を家の中で使える？', 'generator-never-indoors'),
      ('Can I run a generator in the garage?', 'generator-never-indoors'),
      ('雪崩の前兆は？', 'avalanche-sign-stay-away'),
      ('What are the signs of an avalanche?', 'avalanche-sign-stay-away'),
    ]) {
      expect(alerts(q), [id], reason: q);
    }
    for (final q in [
      '水道管が凍ったときは？',
      '津波が来たらどこへ逃げる？',
      '山で道に迷った',
      'How much water do I need for three days?',
    ]) {
      expect(alerts(q), isEmpty, reason: q);
    }
  });

  group('hiking with the core package', () {
    final hiking = KnowledgePackage.open(
      'assets/packages/jp.outdoor.hiking.sqlite',
    );
    final both = KnowledgePackage.merge([core, hiking]);
    final r = Retriever(both);
    List<String> top(String q) => [
      for (final h in r.search(q)) h.passage.source.id,
    ];
    List<String> alerts(String q) => [
      for (final a in both.alerts)
        if (a.matches(q)) a.id,
    ];

    test('finds the hiking sources', () {
      expect(top('山で道に迷ったかもしれない。どうすればいい？'), contains('npa-sounan-gaikyou-r07'));
      expect(top('登山届は出したほうがいい？'), contains('npa-sounan-gaikyou-r07'));
      expect(top('山で雷が鳴ってきたらどうする？').first, startsWith('jma-'));
      expect(
        top('マダニに刺されたらどうすればいい？'),
        anyOf(contains('mhlw-sfts-qa'), contains('rinya-dani')),
      );
      expect(top('スズメバチに刺されないためには？'), contains('rinya-hachi'));
      expect(top('噴火速報が出たらどうする？').first, 'jma-funka-sokuho');
      expect(top('熱中症を防ぐには？'), contains('wbgt-heatillness'));
    });

    test('core questions still find the core sources', () {
      expect(top('津波が来たらどこへ逃げる？').first, 'kantei-tsunami');
      expect(top('けがをして出血しているときは？'), contains('fdma-shiketsu'));
    });

    test('hiking safety lines fire on the right questions', () {
      expect(alerts('山で道に迷った'), contains('lost-go-back'));
      expect(
        alerts('I think I am lost on the trail'),
        contains('lost-go-back'),
      );
      expect(
        alerts('雷が鳴ってきた'),
        containsAll(['thunder-already-danger', 'storm-shelter-now']),
      );
      expect(
        alerts('Thunder in the distance, what now?'),
        contains('thunder-already-danger'),
      );
      expect(alerts('非常用の水はどれくらい必要？'), isEmpty);
      expect(alerts('道に迷ったら交番へ'), isNot(contains('lost-go-back')));
    });
  });

  test('vectors are dropped when one package lacks them', () {
    if (core.vectors.isEmpty) return;
    final bare = KnowledgePackage.merge([core, _withoutVectors(core)]);
    expect(bare.vectors, isEmpty);
  });
}

/// A merged copy of the package with its shipped vectors removed.
KnowledgePackage _withoutVectors(KnowledgePackage p) {
  final copy = KnowledgePackage.merge([p, p]);
  copy.vectors.clear();
  return copy;
}
