// "Cool the body" must not show for a person who is cold: with severe
// hypothermia people may say they are hot. The words are kept narrow, so
// that no one with heat stroke loses the line.
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/cold_person.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';

import 'support/fake_llm.dart';

void main() {
  KnowledgePackage guides() => KnowledgePackage.merge([
    for (final id in ['jp.bousai.core', 'intl.firstaid.basics'])
      KnowledgePackage.open('assets/packages/$id.sqlite'),
  ]);
  final heatSource = Source('heat', '熱中症', '環境省', '', '', '');
  // Wide words: what brings up the line is the guide's business.
  Alert line(String id) => Alert(
    id,
    heatSource,
    '体を冷やす',
    matchAll: const {
      'ja': [
        ['暑', '熱', '真夏', '炎天下'],
      ],
      'en': [
        ['hot', 'heat', 'sun', 'warm'],
      ],
    },
  );
  final heat = line('heatstroke-call-ambulance'), other = line('other');

  test('about a person who is cold', () {
    for (final q in [
      '雪山で友達がぐったり、暑いと言って服を脱ぎ始めた',
      '雪の中にいた人が暑いと言って服を脱ぎ始めた 様子がおかしい',
      '寒い外にいた父が暑がって服を脱いでる ろれつが回らない',
      '凍えてる人を暑い車に入れたらぐったりした',
      '低体温症で震えが止まらない、部屋を暑くしてもいい？ 意識がもうろう',
      '熱中症じゃなくて寒さで意識がもうろうとしてる',
      '雪山で倒れた。熱中症ではありません。体が熱いと言う',
      '体温が34度で暑いと言い意識がもうろう',
      '体温が３３度しかない',
      '体が冷え切った人が暑いと言って服を脱ぎ、倒れた',
      '冷たい海に落ちた人が暑いと言って意識がない',
      '真冬に外で倒れていた人が暑いと言う',
      'he was in the snow and now says he feels so hot, hes taking his '
          'clothes off and not making sense',
      'should I put my hypothermic friend in a hot car, he cant talk',
      'last hot day was ages ago, now its snowing and he is on the ground',
      'He’s freezing and confused, can he sit in the hot car?',
      'My dad is freezing, he says he is hot',
      'Blizzard. She says she is hot and will not wake up',
      "It's not heat stroke, he's hypothermic but says he is so hot",
      'He fell into the icy river and says he is hot',
      'Her body temperature is very low but she feels hot',
      'Out in the cold all night, now he says he is so hot',
    ]) {
      expect(aboutColdPerson([q]), isTrue, reason: q);
    }
  });

  test('not about one: heat, with cold things, chills or a cool place', () {
    for (final q in [
      '炎天下で倒れた。冷たい水や氷で冷やしていい？',
      '真夏の車内に閉じ込められた子供がぐったり',
      '暑い体育館で倒れて、寒気がすると言って震えている',
      '暑さで倒れた人が寒いと言っている',
      '炎天下で倒れた人が凍えるように震えている',
      '暑さで倒れた人を寒い部屋に運んでいい？',
      '暑い日に倒れた。寒い所で休ませた',
      '冷たい川で冷やした。炎天下で倒れた人です',
      '雪子さんが暑さで倒れた',
      '雪まつりのあと、熱中症みたいに体が熱い',
      '雪まつりのあと、ねっちゅうしょうかも',
      '熱中症か低体温症かわからない',
      '避難所の暑さや寒さの対策は？',
      '寒さと暑さに備えるには？',
      'collapsed in the heat, can I use frozen bottles or ice?',
      'She passed out on a hot day and is shivering',
      "She collapsed on a hot day and says she's freezing",
      'He fainted in the heat and is freezing and shaking',
      'He passed out, so hot. The only water here is freezing',
      'The ice pack is freezing, can I put it on his hot skin?',
      'Hot day, he fainted. It is freezing cold water, can I pour it on him?',
      'heatstroke or hypothermia? he is wet and passed out',
      'He has hyperthermia, not hypothermia',
      'Not hypothermia: he was working in the sun',
      'Sun stroke in the snow, what do I do?',
      'Is it cold enough in the fridge?',
    ]) {
      expect(aboutColdPerson([q]), isFalse, reason: q);
    }
  });

  test('the translation counts as well as the question', () {
    expect(aboutColdPerson(['Er lag im Schnee', '雪の中にいて暑いと言う']), isTrue);
    expect(aboutColdPerson(['Hitzschlag im Schnee', '雪の中で熱中症']), isFalse);
  });

  test('pages on heat illness, and not those on hypothermia', () {
    final headings = {
      for (final p in guides().passages)
        if (heatIllnessPage(p)) p.heading,
    };
    expect(headings, containsAll(['熱疲労', '熱中症（熱射病）', '暑さによる障害（暑熱障害）']));
    expect(
      headings.where((h) => h.contains('低体温') || h.contains('凍傷')),
      isEmpty,
    );
    // No other page tells to cool the body.
    for (final p in guides().passages) {
      if (RegExp('体を冷やし|体を冷やす').hasMatch(p.text)) {
        expect(heatIllnessPage(p), isTrue, reason: '${p.heading}: ${p.text}');
      }
    }
  });

  test('the heat stroke line of the bundled guide has the id used here', () {
    final core = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');
    final lines = [
      for (final a in core.alerts)
        if (a.text.contains('熱中症') || a.source.title.contains('熱中症')) a.id,
    ];
    // The line came with 2026.12.4.
    if (core.version.compareTo('2026.12.4') >= 0) expect(lines, isNotEmpty);
    expect(coolingLines, containsAll(lines));
  });

  group('an answer', () {
    Future<(GroundedAnswer, FakeLlm)> ask(
      String q, {
      List<Alert>? lines,
      List<String> replies = const ['OK [1]'],
      KnowledgePackage? help,
    }) async {
      final own = guides()..alerts.addAll(lines ?? [heat, other]);
      final a = GroundedAnswer(q);
      final llm = FakeLlm(replies);
      await GroundedAnswerer(llm, own, help: help).answer(a, () {});
      return (a, llm);
    }

    List<String> ids(GroundedAnswer a) => [for (final l in a.alerts) l.id];
    const cold = '雪の中で倒れて暑いと言って服を脱いでいる';

    test('has the other lines, not this one', () async {
      expect(ids((await ask(cold)).$1), ['other']);
    });

    test('has the line for heat', () async {
      expect(ids((await ask('炎天下で倒れた')).$1), contains(heat.id));
    });

    test(
      'gives the AI no page on heat illness, with or without a line',
      () async {
        // No other page fits this one: no answer, rather than a wrong one.
        const father = '寒い外にいた父が暑いと言ってぐったり';
        for (final lines in [
          [heat, other],
          [heat],
          <Alert>[],
        ]) {
          for (final q in [cold, father, '低体温症で体温が低い']) {
            final (a, _) = await ask(q, lines: lines);
            if (q != father) expect(a.hits, isNotEmpty, reason: q);
            expect(a.hits.where((h) => heatIllnessPage(h.passage)), isEmpty);
          }
        }
        // For heat they are there.
        final (a, _) = await ask('炎天下で倒れて体が熱い。熱中症？');
        expect(a.hits.where((h) => heatIllnessPage(h.passage)), isNotEmpty);
      },
    );

    test('looks at the translated question too', () async {
      final (a, _) = await ask(
        'He is lying there and says he is so hot',
        replies: [cold, 'OK [1]'],
      );
      expect(a.searchQuery, cold);
      expect(ids(a), ['other']);
    });

    test(
      'a hidden line still keeps the question out of the app help',
      () async {
        const q = 'ベースキャンプの雪の中で暑いと言って倒れた。アプリの使い方は？';
        final help = KnowledgePackage.merge([
          KnowledgePackage.open('assets/packages/jp.outdoor.hiking.sqlite'),
        ]);
        final (a, _) = await ask(q, lines: [heat], help: help);
        final fromHelp = {for (final p in help.passages) p.source.id};
        expect(a.alerts, isEmpty);
        expect(
          a.hits.map((h) => h.passage.source.id).toSet().intersection(fromHelp),
          isEmpty,
        );
        // Without the line, the same question goes to the help.
        final (b, _) = await ask(q, lines: [], help: help);
        expect(
          b.hits.map((h) => h.passage.source.id).toSet().intersection(fromHelp),
          isNotEmpty,
        );
      },
    );
  });
}
