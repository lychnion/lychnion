import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/bundled_packages.dart';
import 'package:lychnion/knowledge/cold_person.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/not_responding.dart';
import 'package:lychnion/knowledge/retriever.dart';

import 'support/fake_llm.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final all = KnowledgePackage.merge([
    for (final id in bundledPackages)
      KnowledgePackage.open('assets/packages/$id.sqlite'),
  ]);
  final line = all.alerts.where((l) => l.id == noResponseLine).toList();
  CprNeed need(String q) => cprNeed([q], line);

  test('sure when someone does not respond now', () {
    for (final q in [
      'my kid drowned in the pool, not breathing',
      '子供がプールでおぼれて息をしていない',
      '父が急に倒れて息してない どうしたらいい',
      '呼んでも返事ない',
      'he was awake a minute ago, now he doesn’t respond',
      'さっきまで話してたのに、意識がない',
      'she was talking and then she stopped breathing',
      "told me she's fine and just tired. now I can't wake her",
      'さっき倒れて反応がない',
      '子供が今は反応しません',
      "he won't wake up this morning",
      'he tipped sideways, wont come round',
      'さっき薬を飲んだのに いまゆすってもおきない',
      'he no longer responds',
      'she is not really conscious',
      'he has been unresponsive for a few minutes',
      'not breathing for 2 minutes',
      'he swallowed a lot of water and is not breathing',
      '川で水を飲み込んで息をしていない',
      'つまり息をしていないんです',
      '牛が倒れてきて下敷きになった父が息をしていない',
      'the horse collapsed on him and he is not breathing',
      'the man in the car is not moving',
      '餅を詰まらせた祖母が意識なくなった どうしよう',
      'he was choking on steak and now he is unconscious',
      '団子詰まらせて倒れた 息なし',
    ]) {
      expect(need(q), CprNeed.yes, reason: q);
      expect(cprNeed([q], const []), CprNeed.no, reason: 'no line: $q');
    }
  });

  test('words that sound awake never take the pages away', () {
    for (final q in [
      // Someone else, or the one who asks.
      '子供が溺れた！いま救急車に電話してる',
      '父が溺れた 今119番に電話してる',
      'he collapsed, on the phone talking to the ambulance',
      'my friend collapsed, the man next to me is talking to 911',
      'my baby is not breathing, I am crying',
      'dad is not breathing, mom is crying',
      '息してない。母が泣いている',
      '父が溺れた 子供が泣いてる',
      'dad collapsed and the kids are crying what do I do',
      'my friend passed out, his girlfriend is screaming',
      'he is not breathing and nobody is coming to help',
      'my dad collapsed, the ambulance is coming around 10 minutes',
      'my friend collapsed, who can talk me through cpr',
      '子供が溺れてるのに気がついた',
      '目が覚めたら隣の人が意識がなかった',
      // Before.
      '子供が溺れた さっきまで元気にしてた',
      'さっきまで元気だったのに急に倒れた',
      'さっき起きてきた父が急に意識を失った',
      'お餅を食べていた祖父が意識を失った',
      'he was laughing and talking then suddenly collapsed',
      'He was eating and went unconscious',
      // Not a fact.
      '父が倒れてけいれんが起きた',
      '急に倒れた 何が起きたの',
      '急に倒れた 受け答えできる状態じゃない',
      '人が倒れてる 歩ける状態ではない',
      '息をしていない。意識があるかわからない',
      "she's not breathing, please tell me she is okay",
      'he is not breathing or talking',
      '母が急に倒れた 目を開けたまま',
      'he collapsed and is barely conscious',
      // Throats, animals, machines.
      '子供が溺れた 喉に水が詰まってるかも',
      '溺れた子の喉から水が出る',
      '喉が渇いたと言っていた父が息をしていない',
      'He was coughing up blood and is not breathing',
      '餅が詰まって息してない',
      '父が餅を喉に詰まらせて苦しそう',
      "The dog collapsed next to grandpa who isn't breathing",
      '牛が倒れてる横でじいちゃんが息をしていない',
      '車が急に止まって父が動かない',
      '急に倒れた 動けない',
      '木村さんが倒れた',
      'テレビを見てて倒れた',
      // Awake: the answer then speaks of both cases.
      'my wife fainted but she is awake and talking',
      'さっき妻が気を失ったけど、今は目が覚めて普通に話してる。病院行くべき？',
      '溺れたけど意識ははっきりしてる',
      'hes waving at us, was lifeless when they got him',
    ]) {
      expect(need(q), isNot(CprNeed.no), reason: q);
      expect(cprPages(all, [q], line).length, greaterThan(1), reason: q);
    }
  });

  test('not sure when it sounds awake, or is over', () {
    for (final q in [
      'my wife fainted but she is awake and talking',
      'He was unconscious, came to after a minute',
      '溺れたけど意識ははっきりしてる',
      'awake now but was unconscious 5 min ago',
      'もう目が合うし笑ってる でもさっきまで息してなかった',
      'he collapsed on the station stairs',
      "found him behind the shed, he wasn't breathing, what do i do",
      'hamster is cold and not moving is he dead or hibernating',
      'not breathing but still standing, hands on his throat, sushi',
      '意識を失いかけた',
      '気絶から覚めた',
      'AEDの使い方',
    ]) {
      expect(need(q), CprNeed.unclear, reason: q);
      expect(cprPages(all, [q], line), hasLength(2), reason: q);
    }
  });

  test('no pages when no person may be meant', () {
    for (final q in [
      'テレビが急に倒れた',
      '木が突然倒れた 道がふさがってる',
      'おぼれた夢を見た',
      '発電機が止まった 動かん',
      "my dog isn't breathing",
      '妊娠中 お腹の赤ちゃんが動かない気がする',
      '雪山で高山病になった人の意識がもうろうとしている',
      '車が雪に埋まって動けない',
      '登山中に足をくじいて動けない',
      "I can't move my leg",
    ]) {
      expect(need(q), CprNeed.no, reason: q);
    }
  });

  test('how to do compressions only when clearly a child or an adult', () {
    String? third(String q) {
      final p = cprPages(all, [q], line);
      return p.length < 3
          ? null
          : p[2].heading.startsWith('胸骨圧迫')
          ? 'adult'
          : 'child';
    }

    for (final q in [
      '父が息をしていない',
      '80歳の父が息をしていない',
      '夫が急に息をしていない',
      '父が急に倒れて息してない どうしたらいい',
      '父が倒れて呼んでも返事しない',
      '息子の野球の試合でコーチが倒れて息してない',
      'my 80 year old dad is not breathing',
      'my husband is not breathing, the kids are here',
      'the kids found him. my dad is not breathing',
      '夫が反応ない 子供が横にいる',
    ]) {
      expect(third(q), 'adult', reason: q);
    }
    for (final q in [
      '娘が息をしていない',
      'うちの子が息をしていない',
      '次男が息をしていない',
      'うちのチビが息してない',
      '3歳の子が息をしていない',
      '生後2日の子が息をしていない',
      '６か月の赤ちゃんが息をしていない',
      '赤ちゃんの息がない',
      'my daughter is not breathing',
      'my 3 yr old is not breathing',
      '2 yo, not breathing',
      "she's 2 and not breathing",
      'he is two, not breathing',
      'my kindergartener is not breathing',
      'he is not breathing, he is 8 years old',
    ]) {
      expect(third(q), 'child', reason: q);
    }
    for (final q in [
      // Nobody named, or it may be either.
      'he is not breathing',
      '息してない',
      '弟が息をしていない',
      '父が呼んでも起きない',
      '夫は35歳で出張中です。弟が息をしていない',
      'my husband is calling 119, she is not breathing',
      'the little guy isnt breathing',
      // Both named.
      'my wife says our baby is not breathing',
      '45歳の息子が息をしていない',
      '32歳の母です。息子が息をしていない',
      "I'm a 30 year old mom and my son is not breathing",
      'my baby is not breathing, I am 25 years old',
      'the man holding a baby collapsed and is not breathing',
      // The child is not the one.
      "my kid's coach is not breathing",
      "my son's friend is not breathing",
      '子供会で人が倒れて息をしていない',
      'oh boy he is not breathing',
    ]) {
      expect(third(q), isNull, reason: q);
    }
    // The question and its translation disagree.
    expect(
      cprPages(all, ['父が息をしていない', 'my son is not breathing'], line),
      hasLength(2),
    );
  });

  test('both cases only without another danger, not for a how-to', () {
    final other = all.alerts.firstWhere((l) => l.id != noResponseLine);
    for (final q in [
      'we dug him out, he was not breathing',
      '歌うたってる うちの子 1時間前プールで溺れた',
      '抱っこしたらぎゅってしてくる 揺すっても起きなかった子',
    ]) {
      expect(speakOfBothCases([q], line), isTrue, reason: q);
      expect(speakOfBothCases([q], [...line, other]), isFalse, reason: q);
    }
    expect(speakOfBothCases(['AEDの使い方'], line), isFalse);
    expect(speakOfBothCases(['he is not breathing'], line), isFalse);
  });

  test('a long text takes no time', () {
    for (final w in [
      'awake 息してない ',
      'talking ',
      '一',
      'not breathing for ',
      '1',
    ]) {
      final t = Stopwatch()..start();
      cprPages(all, [w * 10000], line);
      expect(t.elapsedMilliseconds, lessThan(1000), reason: w);
    }
  });

  group('pages', () {
    List<String> headings(String q, [List<Alert>? lines]) => [
      for (final p in cprPages(all, [q], lines ?? line)) p.heading,
    ];

    test('check, breathing and compressions, for a child its own', () {
      expect(headings('父が息してない'), [
        startsWith('人が倒れていたら'),
        startsWith('呼吸の確認'),
        startsWith('胸骨圧迫（心臓マッサージ）のやり方 成人'),
      ]);
      for (final q in ['赤ちゃんが息してない', '3歳の子が反応ない', 'my toddler is limp']) {
        expect(headings(q).last, startsWith('子ども（小児）'), reason: q);
      }
    });

    test('one fewer with another safety line, but not for a child', () {
      final two = [
        ...line,
        ...all.alerts.where((l) => avalancheLines.contains(l.id)),
      ];
      expect(two, hasLength(2));
      expect(headings('友達を掘り出した 息してない', two), hasLength(2));
      expect(headings('息子を掘り出した 息してない', two), hasLength(3));
    });

    test('none without the line', () {
      expect(headings('息してない', const []), isEmpty);
    });
  });

  group('answer', () {
    Future<GroundedAnswer> ask(String q) async {
      final a = GroundedAnswer(q);
      await GroundedAnswerer(FakeLlm(['OK [1]']), all).answer(a, () {});
      return a;
    }

    test('reads the pages first and keeps those the question found', () async {
      final a = await ask('子供がプールでおぼれて息をしていない');
      expect(a.alerts.map((l) => l.id), [noResponseLine]);
      expect(a.hits.take(3).map((h) => h.passage.heading), [
        startsWith('人が倒れていたら'),
        startsWith('呼吸の確認'),
        startsWith('子ども（小児）'),
      ]);
      final ids = [for (final h in a.hits) h.passage.id];
      expect(ids.toSet(), hasLength(ids.length), reason: 'no page twice');
    });

    test('tells the AI whom compressions are for', () async {
      for (final (q, ja, note) in [
        ('父が息をしていない', null, '反応がない人だけ'),
        ('my dad is not breathing', '父が息をしていない', 'does not respond'),
        ('父が溺れたけど意識ははっきりしてる', null, '反応がない人だけ'),
        ('テレビが急に倒れた', null, null),
      ]) {
        final llm = FakeLlm([?ja, 'OK [1]']);
        await GroundedAnswerer(llm, all).answer(GroundedAnswer(q), () {});
        for (final n in ['反応がない人だけ', 'does not respond, never']) {
          expect(
            (llm.prompt ?? '').contains(n),
            note != null && n.startsWith(note),
            reason: '$q: $n',
          );
        }
      }
    });

    test('speaks of both cases when it is unclear', () async {
      Future<String> prompt(String q, [String? ja]) async {
        final llm = FakeLlm([?ja, 'OK [1]']);
        await GroundedAnswerer(llm, all).answer(GroundedAnswer(q), () {});
        return llm.prompt!;
      }

      expect(await prompt('課長が床に倒れてて 声かけても反応なかった'), contains('2文目は'));
      expect(await prompt('父が息をしていない'), isNot(contains('2文目は')));
      expect(
        await prompt(
          'found him behind the shed, he was not breathing',
          '小屋の裏で見つけたとき、呼吸がありませんでした',
        ),
        contains('If they are awake now,'),
      );
    });

    test('a prompt that is too long keeps the first two pages', () async {
      const q = '子供がプールでおぼれて息をしていない';
      final whole = FakeLlm();
      await GroundedAnswerer(whole, all).answer(GroundedAnswer(q), () {});
      final a = GroundedAnswer(q);
      final llm = FakeLlm(['OK [1]'], whole.prompt!.length - 1);
      await GroundedAnswerer(llm, all).answer(a, () {});
      expect(a.text, 'OK [1]');
      expect(llm.prompts.length, greaterThan(1));
      expect(a.hits.take(2).map((h) => h.passage.heading), [
        startsWith('人が倒れていたら'),
        startsWith('呼吸の確認'),
      ]);
    });

    test('the page on compressions goes after those on neither', () async {
      final keep = GroundedAnswerer.fewer(
        [for (final p in all.passages.take(4)) Hit(p, 1)],
        needed: {all.passages.first.id},
        vital: {all.passages[1].id},
      )!;
      expect(keep.map((h) => h.passage.id), contains(all.passages.first.id));
      final less = GroundedAnswerer.fewer(
        keep.take(2).toList(),
        needed: {all.passages.first.id},
        vital: {all.passages[1].id},
      )!;
      expect(less.single.passage.id, all.passages[1].id);
    });

    test('a page on warming stays when the prompt is too long', () async {
      const q = '吹雪で車が埋まり中で父の反応がない 寒い';
      final whole = FakeLlm();
      await GroundedAnswerer(whole, all).answer(GroundedAnswer(q), () {});
      final a = GroundedAnswer(q);
      final llm = FakeLlm(['OK [1]'], whole.prompt!.length - 400);
      await GroundedAnswerer(llm, all).answer(a, () {});
      expect(a.text, 'OK [1]');
      expect(a.hits.where((h) => coldPage(h.passage)), isNotEmpty);
      expect(
        a.hits.where((h) => h.passage.heading.startsWith('呼吸の確認')),
        isNotEmpty,
      );
    });

    test('how to do compressions not for someone who is awake', () async {
      final a = await ask('父が溺れたけど意識ははっきりしてる');
      expect(a.alerts.map((l) => l.id), contains(noResponseLine));
      expect(
        a.hits.where((h) => h.passage.heading.startsWith('胸骨圧迫')),
        isEmpty,
      );
    });
  });
}
