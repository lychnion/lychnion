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
  bool adds(List<String> q) => cprNeed(q, line) != CprNeed.no;

  test('for someone who does not respond', () {
    for (final q in [
      'my kid drowned in the pool, not breathing',
      '子供がプールでおぼれて息をしていない',
      '父が急に倒れて息してない どうしたらいい',
      '呼んでも返事ない',
      'he was awake a minute ago, now he doesn’t respond',
      'さっきまで話してたのに、意識がない',
      'she was talking and then she stopped breathing',
      'おぼれた',
    ]) {
      expect(adds([q]), isTrue, reason: q);
      expect(cprNeed([q], const []), CprNeed.no, reason: 'no line: $q');
    }
  });

  test('not for someone who is awake now', () {
    for (final q in [
      'さっき妻が気を失ったけど、今は目が覚めて普通に話してる。病院行くべき？',
      'my wife fainted but she is awake and talking',
      'He was unconscious, came to after a minute',
      '溺れたけど意識ははっきりしてる',
      '車が雪に埋まって動けない',
      '登山中に足をくじいて動けない',
      "I can't move my leg",
    ]) {
      expect(adds([q]), isFalse, reason: q);
    }
  });

  test('what is said of the past does not count for someone awake', () {
    for (final q in [
      'awake now but was unconscious 5 min ago',
      'shes sitting up and talking, she had gone unconscious',
    ]) {
      expect(cprNeed([q], line), CprNeed.no, reason: q);
    }
    for (final q in [
      "told me she's fine and just tired. now I can't wake her",
      'さっき倒れて反応がない',
      '子供が今は反応しません',
      "he won't wake up this morning",
      'he tipped sideways, wont come round',
      'さっき薬を飲んだのに いまゆすってもおきない',
    ]) {
      expect(cprNeed([q], line), CprNeed.yes, reason: q);
    }
  });

  test('words about someone else do not make the person awake', () {
    for (final q in [
      'my baby is not breathing or crying',
      'he is not breathing or talking',
      'he is not breathing, I am talking to 119',
      'my baby is not breathing, I am crying',
      'dad is not breathing, mom is crying',
      '息してない。母が泣いている',
      '意識がない。誰も返事してくれず私が泣いてる',
      'he is not breathing and nobody is coming to help',
      'unresponsive and no one is coming to help us',
      'I found him not breathing when I came back',
      "she's not breathing, please tell me she is okay",
      '息をしていない。意識があるかわからない',
      'he no longer responds',
      'she is not really conscious',
      'he is not even awake',
      'he has been unresponsive for a few minutes',
      'not breathing for 2 minutes',
      'he swallowed a lot of water and is not breathing',
      '川で水を飲み込んで息をしていない',
      'つまり息をしていないんです',
      '子供のどちらも息をしていない',
      '牛が倒れてきて下敷きになった父が息をしていない',
      'the horse collapsed on him and he is not breathing',
      '夢中で走ってた子が倒れて動かない',
      'the man in the car is not moving',
    ]) {
      expect(cprNeed([q], line), CprNeed.yes, reason: q);
    }
    for (final q in [
      'not breathing and not responding, is she fine now',
      'さっきまで元気だったのに急に倒れた',
      'he was laughing and talking then suddenly collapsed',
      '木村さんが倒れた',
      'テレビを見てて倒れた',
      '自転車で倒れた人',
    ]) {
      expect(cprNeed([q], line), CprNeed.unclear, reason: q);
    }
    // The person themselves, named twice.
    expect(cprNeed(['dad fainted, now dad is talking'], line), CprNeed.no);
  });

  test('weak words never leave the pages out', () {
    for (final q in [
      '座っていた父が急に意識を失った',
      '食事を食べていた祖父が気絶した',
      'お餅を食べていた祖父が意識を失った',
      '大丈夫だって言った直後に意識を失った',
      'さっき起きてきた父が急に意識を失った',
      '座ってた母が突然倒れた',
      'He was eating and went unconscious',
      'we were laughing and he went limp',
      'After drinking a lot last night my friend is unresponsive',
      'He was sitting in his chair, unresponsive when I got home this morning',
      "my friend was drinking and passed out, we can't get him up",
      'my dad collapsed while eating dinner',
      'she woke up fine this morning and collapsed at noon',
      'she keeled over while playing cards',
      "He's lying on the floor, eyes open, not saying anything",
      'his eyes rolled back and he says nothing',
      'He collapsed. He is breathing now and then, gasping',
      "The dog collapsed next to grandpa who isn't breathing",
      '牛が倒れてる横でじいちゃんが息をしていない',
      "The horse collapsed on top of him, he's not breathing",
      'He had a sore throat yesterday, now he is not breathing',
      'He was coughing up blood and is not breathing',
      '喉が渇いたと言っていた父が息をしていない',
      '川から引き上げた人が息をしていない。喉に水があるかも',
      '車が急に止まって父が動かない',
      "My uncle is in a car, engine stopped, he's not moving",
    ]) {
      expect(adds([q]), isTrue, reason: q);
    }
    expect(
      adds(['父が急に倒れた', 'My father suddenly collapsed while eating']),
      isTrue,
    );
    for (final q in ['意識を失いかけた', '気絶しそう', '気絶から覚めた']) {
      expect(cprNeed([q], line), isNot(CprNeed.yes), reason: q);
    }
  });

  test('compressions for a child only when the child does not respond', () {
    String third(String q) => cprPages(all, [q], line)[2].heading;
    for (final q in [
      '80歳の父が息をしていない',
      '45歳の夫が反応ない',
      '４５歳の息子が息をしていない',
      'my 80 year old dad is not breathing',
      'my husband is not breathing, the kids are here',
      'our kids found my dad, he is not breathing',
      '男性が息をしていない',
      '子供会で会長さんが息をしていない',
      "my son's teacher is not breathing",
      'oh boy he is not breathing',
      'he is not breathing',
    ]) {
      expect(third(q), startsWith('胸骨圧迫'), reason: q);
    }
    for (final q in [
      '娘が息をしていない',
      'うちの子が息をしていない',
      '生後2日の子が息をしていない',
      '幼稚園の子が息をしていない',
      '弟（5さい）が息をしていない',
      '4ヶ月の娘が息をしていない 私は32歳',
      '私は35歳。子供が息をしていない',
      "I'm 30 years old and my baby is not breathing",
      'my baby is not breathing, I am 25 years old',
      'my little one is not breathing',
      "she's 2 and not breathing",
      'my sister who is 5 is not breathing',
      "he’s only 3, he's not breathing",
      'my little brother, age 4, is not breathing',
      'a six year old is not breathing',
      '3歳の子が息をしていない',
      '６か月の赤ちゃんが息をしていない',
      '母です。赤ちゃんが息をしていない',
      'my daughter is not breathing',
      'my 3 yr old is not breathing',
      'my 5 y/o is not breathing',
      '2 yo, not breathing',
      'my wife says our baby is not breathing',
      'my son is not breathing',
      'he is not breathing, he is 8 years old',
    ]) {
      expect(third(q), contains('乳児'), reason: q);
    }
  });

  test('both cases only without another danger, not for a how-to', () {
    final other = all.alerts.firstWhere((l) => l.id != noResponseLine);
    const q = 'we dug him out, he was not breathing';
    for (final q in [
      q,
      '歌うたってる うちの子 1時間前プールで溺れた',
      '抱っこしたらぎゅってしてくる 揺すっても起きなかった子',
    ]) {
      expect(speakOfBothCases([q], line), isTrue, reason: q);
    }
    expect(speakOfBothCases([q], [...line, other]), isFalse);
    expect(speakOfBothCases(['AEDの使い方'], line), isFalse);
    expect(speakOfBothCases(['he is not breathing'], line), isFalse);
  });

  test('unclear when nothing says how the person is now', () {
    for (final q in [
      'he collapsed on the station stairs',
      // Weak signs of being awake.
      "shes smiling at me now but she wasn't breathing when we found her",
      'もう目が合うし笑ってる でもさっきまで息してなかった',
      'baby stopped breathing for like 10 secs, breathing fine now',
      'hes waving at us, was lifeless when they got him',
      "found him behind the shed, he wasn't breathing, what do i do",
      'AEDの使い方',
    ]) {
      expect(cprNeed([q], line), CprNeed.unclear, reason: q);
      expect(cprPages(all, [q], line), hasLength(2), reason: q);
    }
  });

  test('for choking only when they do not respond', () {
    for (final q in ['父が餅を喉に詰まらせて苦しそう', '父が窒息している', '餅が詰まって息ができない']) {
      expect(adds([q]), isFalse, reason: q);
    }
    for (final q in [
      '餅が詰まって息してない',
      "my dad is choking on mochi, he's not breathing",
      'not breathing but still standing, hands on his throat, sushi',
      'hamster is cold and not moving is he dead or hibernating',
    ]) {
      expect(cprNeed([q], line), CprNeed.unclear, reason: q);
    }
    for (final q in [
      '餅を詰まらせた祖母が意識なくなった どうしよう',
      'he was choking on steak and now he is unconscious',
      'baby choked on a toy and went limp',
      '団子詰まらせて倒れた 息なし',
    ]) {
      expect(adds([q]), isTrue, reason: q);
    }
  });

  test('not for things', () {
    for (final q in [
      'テレビが急に倒れた',
      '木が突然倒れた 道がふさがってる',
      'おぼれた夢を見た',
      '発電機が止まった 動かん',
      "my dog isn't breathing",
      '妊娠中 お腹の赤ちゃんが動かない気がする',
      '雪山で高山病になった人の意識がもうろうとしている',
    ]) {
      expect(adds([q]), isFalse, reason: q);
    }
  });

  test('the typed question counts before its translation', () {
    expect(adds(['he is not responding', '彼は話しています']), isTrue);
    expect(adds(['she is awake now', '彼女は意識がない']), isFalse);
    expect(adds(['wie geht es', '息をしていない']), isTrue);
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
        ('父が溺れたけど意識ははっきりしてる', null, null),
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

    test('not for someone who is awake', () async {
      final a = await ask('父が溺れたけど意識ははっきりしてる');
      expect(a.alerts.map((l) => l.id), contains(noResponseLine));
      expect(
        a.hits.where((h) => h.passage.heading.startsWith('胸骨圧迫')),
        isEmpty,
      );
    });
  });
}
