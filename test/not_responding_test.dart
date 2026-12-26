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
  bool sure(String q) => surelyNotResponding([q]);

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
      expect(sure(q), isTrue, reason: q);
      expect(speakOfBothCases([q], line), isFalse, reason: q);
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
      'not breathing but still standing, hands on his throat, sushi',
      '意識を失いかけた',
      '気絶から覚めた',
      'AEDの使い方',
    ]) {
      expect(sure(q), isFalse, reason: q);
    }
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
    for (final q in [
      'AEDの使い方',
      'テレビが急に倒れた',
      '木が突然倒れた 道がふさがってる',
      "my dog isn't breathing",
      '発電機が止まった 動かん',
    ]) {
      expect(speakOfBothCases([q], line), isFalse, reason: q);
    }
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
      speakOfBothCases([w * 10000], line);
      expect(t.elapsedMilliseconds, lessThan(1000), reason: w);
    }
  });

  test('the pages: check the response, then the breathing', () {
    final two = [
      ...line,
      ...all.alerts.where((l) => avalancheLines.contains(l.id)),
    ];
    for (final lines in [line, two]) {
      expect(cprPages(all, lines).map((p) => p.heading), [
        startsWith('人が倒れていたら'),
        startsWith('呼吸の確認'),
      ]);
    }
    expect(cprPages(all, line).last.text, contains('胸骨圧迫'));
    expect(cprPages(all, const []), isEmpty);
    expect(cprPages(all, two.skip(1).toList()), isEmpty);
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
      expect(a.hits.take(2).map((h) => h.passage.heading), [
        startsWith('人が倒れていたら'),
        startsWith('呼吸の確認'),
      ]);
      final ids = [for (final h in a.hits) h.passage.id];
      expect(ids.toSet(), hasLength(ids.length), reason: 'no page twice');
    });

    // No word may take the pages away: each of these did in an earlier version.
    test('reads the pages whenever the line shows', () async {
      for (final q in [
        '子供が溺れた！いま救急車に電話してる',
        'he collapsed, on the phone talking to the ambulance',
        'dad collapsed and the kids are crying what do I do',
        '子供が溺れた さっきまで元気にしてた',
        'He was eating and went unconscious',
        '父が倒れてけいれんが起きた',
        '急に倒れた 受け答えできる状態じゃない',
        '母が急に倒れた 目を開けたまま',
        '子供が溺れた 喉に水が詰まってるかも',
        "The dog collapsed next to grandpa who isn't breathing",
        'the dog collapsed and my toddler too, both not breathing',
        'エアコンが動かないから練炭を使ったら旦那が動かない',
        'drowsy from the stove fumes, barely responding',
        'ストーブつけてたら嫁が動けなくなって目がうつろ',
        '大丈夫 息してない うちの子',
        'My wife passed out but she is awake and talking now',
        'テレビが急に倒れた',
      ]) {
        final a = await ask(q);
        if (!a.alerts.any((l) => l.id == noResponseLine)) {
          fail('the line does not show: $q');
        }
        expect(
          a.hits.map((h) => h.passage.heading),
          containsAllInOrder([startsWith('人が倒れていたら'), startsWith('呼吸の確認')]),
          reason: q,
        );
      }
    });

    // In the order of the lines: out of the avalanche's way comes first.
    test('the page of a line above comes before these pages', () async {
      for (final (q, first) in [
        ('雪崩から友達を掘り出した 息をしていない', '雪崩'),
        ('津波警報が出てる 父が息をしていない', '津波'),
      ]) {
        final a = await ask(q);
        final at = a.alerts.indexWhere((l) => l.id == noResponseLine);
        expect(at, greaterThan(0), reason: q);
        final headings = [for (final h in a.hits) h.passage.heading];
        final cpr = headings.indexWhere((h) => h.startsWith('人が倒れていたら'));
        expect(cpr, greaterThan(0), reason: q);
        expect(
          a.hits.take(cpr).map((h) => h.passage.id),
          everyElement(
            isIn([for (final l in a.alerts.take(at)) all.passageOf(l)!.id]),
          ),
          reason: '$q: $first',
        );
        expect(headings[cpr + 1], startsWith('呼吸の確認'), reason: q);
      }
    });

    test('the page of a line below comes after these pages', () async {
      final a = await ask('雷に打たれた人が倒れて息をしていない');
      expect(a.alerts.first.id, noResponseLine);
      expect(a.alerts.length, greaterThan(1));
      expect(a.hits.take(2).map((h) => h.passage.heading), [
        startsWith('人が倒れていたら'),
        startsWith('呼吸の確認'),
      ]);
    });

    // The page on breathing does not name the animal of the question.
    test('reads both pages also after a bite', () async {
      for (final q in [
        'マムシにかまれて意識がない',
        'stung by a hornet, now he has collapsed and doesnt answer',
      ]) {
        final a = await ask(q);
        expect(a.alerts.map((l) => l.id), contains(noResponseLine));
        expect(
          a.hits.map((h) => h.passage.heading),
          containsAllInOrder([startsWith('人が倒れていたら'), startsWith('呼吸の確認')]),
          reason: q,
        );
      }
    });

    test('speaks of both cases in another language too', () async {
      final llm = FakeLlm(['課長が床に倒れてて 声かけても反応なかった', 'OK [1]']);
      await GroundedAnswerer(
        llm,
        all,
      ).answer(GroundedAnswer('과장이 바닥에 쓰러져 있었고 불러도 반응이 없었어요'), () {});
      expect(llm.prompt, contains('in the language of the question'));
    });

    test('tells the AI whom compressions are for', () async {
      for (final (q, ja, note) in [
        ('父が息をしていない', null, '反応がない人だけ'),
        ('my dad is not breathing', '父が息をしていない', 'does not respond'),
        ('父が溺れたけど意識ははっきりしてる', null, '反応がない人だけ'),
        ('停電に備えるには', null, null),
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

      // Begins with these two: "answer in two" left no room for a wound.
      expect(await prompt('課長が床に倒れてて 声かけても反応なかった'), contains('次の2文で始めてください'));
      expect(await prompt('父が息をしていない'), isNot(contains('2文目は')));
      expect(
        await prompt(
          'found him behind the shed, he was not breathing',
          '小屋の裏で見つけたとき、呼吸がありませんでした',
        ),
        allOf(
          contains('Begin the answer with these two sentences.'),
          contains('If they are awake now,'),
        ),
      );
    });

    test('a prompt that is too long keeps the two pages', () async {
      const q = '雪崩から友達を掘り出した 息をしていない';
      final whole = FakeLlm();
      await GroundedAnswerer(whole, all).answer(GroundedAnswer(q), () {});
      final a = GroundedAnswer(q);
      final llm = FakeLlm(['OK [1]'], whole.prompt!.length - 1);
      await GroundedAnswerer(llm, all).answer(a, () {});
      expect(a.text, 'OK [1]');
      expect(llm.prompts.length, greaterThan(1));
      expect(
        a.hits.map((h) => h.passage.heading),
        containsAllInOrder([startsWith('人が倒れていたら'), startsWith('呼吸の確認')]),
      );
    });

    test('a page needed beside the vital ones goes after the others', () async {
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
  });
}
