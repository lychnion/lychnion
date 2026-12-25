import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/app_help.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/heat_or_cold.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion_guide/lychnion_guide.dart';

import 'support/fake_llm.dart';
import 'support/heat_cold_questions.dart';

const _noResponse = 'carbon-monoxide-no-response';

void main() {
  late Directory tmp;
  late KnowledgePackage guide, heatOnly;

  // A made-up guide: the released heat words, and a line for cold people
  // that matches as much as the heat line, so that only the rule decides.
  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('heat_or_cold');
    final heatJa = heatLineWords['ja']!, heatEn = heatLineWords['en']!;
    const cold = ['低体温', '寒', '冷', '震え', '熱', '暑', '炎天下', '日射病'];
    const coldEn = ['cold', 'hypotherm', 'heat', 'hot', 'sun'];
    GuideAlert line(String id, List<List<String>> ja, List<List<String>> en) =>
        GuideAlert(
          id: id,
          sourceId: 's1',
          text: id,
          matchAll: ja,
          textEn: id,
          matchAllEn: en,
        );
    KnowledgePackage write(String name, List<GuideAlert> alerts) =>
        KnowledgePackage.open(
          writeGuide(
            File('${tmp.path}/$name.sqlite'),
            meta: const {'id': 'jp.g', 'version': '1', 'language': 'ja'},
            sources: const [
              GuideSource(
                id: 's1',
                title: '応急手当',
                publisher: '市',
                url: 'https://example.org',
                licence: 'CC BY 4.0',
                attribution: '市',
              ),
            ],
            passages: const [
              GuidePassage(
                sourceId: 's1',
                heading: '意識',
                text: '意識がない人は救急車を呼びます。',
              ),
            ],
            alerts: alerts,
          ).path,
        );
    final heat = line(heatLineId, heatJa, heatEn);
    guide = write('g', [
      line(
        _noResponse,
        [
          ['意識'],
        ],
        [
          ['unconscious', 'confused'],
        ],
      ),
      heat,
      line(coldLineId, const [cold], const [coldEn]),
    ]);
    heatOnly = write('heat', [heat]);
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  Set<String> shown(List<String> texts) => {
    for (final a in withoutOppositeLine(
      matchingLines(guide.alerts, texts),
      texts,
    ))
      a.id,
  };

  test('questions about heat keep the line "cool the body"', () {
    for (final q in heatQuestions) {
      expect(shown([q]), contains(heatLineId), reason: q);
    }
  });

  test('questions about cold never show the line "cool the body"', () {
    // Some only stay clear of it by the guide's own words, others by the rule.
    var hidden = 0;
    for (final q in coldQuestions) {
      expect(shown([q]), isNot(contains(heatLineId)), reason: q);
      if (matchingLines(guide.alerts, [q]).any((a) => a.id == heatLineId)) {
        hidden++;
      }
    }
    expect(hidden, greaterThan(0), reason: 'the rule was not tested');
  });

  test('a question that names heat illness never shows "wrap up"', () {
    for (final q in const [
      '熱中症で意識がない。冷たい水をかける？',
      '熱中症の人が寒いと言って震えている',
      'Heatstroke, he is confused: should I use icy water?',
      'She collapsed from heat and now feels cold',
    ]) {
      expect(
        matchingLines(guide.alerts, [q]).map((a) => a.id),
        contains(coldLineId),
        reason: q,
      );
      expect(shown([q]), isNot(contains(coldLineId)), reason: q);
      expect(shown([q]), contains(heatLineId), reason: q);
    }
  });

  test('a question with neither shows every line that matches', () {
    expect(shown(['暑い部屋で意識がない']), {_noResponse, heatLineId, coldLineId});
  });

  test('other lines stay, in their order', () {
    for (final q in ['低体温症の母、意識がない。暑いお風呂に入れる？', '熱中症で意識がない、寒い']) {
      expect(shown([q]).first, _noResponse, reason: q);
      expect(shown([q]), hasLength(2), reason: q);
    }
  });

  test('capital letters do not matter', () {
    expect(shown(['UNCONSCIOUS FROM HYPOTHERMIA, HOT TENT OK?']), {
      _noResponse,
      coldLineId,
    });
  });

  test('the word lists have no empty word and no capital letter', () {
    // An empty word is in every question; a capital letter never matches the
    // lower-case question.
    for (final w in [...namesHeatIllness, ...coldWords]) {
      expect(w.trim(), isNotEmpty);
      expect(w, w.toLowerCase());
    }
  });

  group('an answer', () {
    Future<GroundedAnswer> ask(
      String q, {
      String lang = 'ja',
      List<String> replies = const ['救急車を呼びます [1]。'],
      KnowledgePackage? from,
      KnowledgePackage? help,
    }) async {
      final a = GroundedAnswer(q, lang: lang);
      await GroundedAnswerer(
        FakeLlm(replies),
        from ?? guide,
        help: help,
      ).answer(a, () {});
      return a;
    }

    Set<String> ids(GroundedAnswer a) => {for (final l in a.alerts) l.id};

    test('leaves out the opposite line', () async {
      expect(ids(await ask('低体温症で意識がもうろう。暑い部屋に移す？')), {
        _noResponse,
        coldLineId,
      });
      expect(ids(await ask('熱中症で意識がない、寒い')), {_noResponse, heatLineId});
    });

    test('reads the cold words in the question when only its translation '
        'matches the heat line', () async {
      final a = await ask(
        'Grandpa is freezing and dazed',
        lang: 'en',
        replies: ['暑い部屋で意識がもうろうとしている', 'Call an ambulance [1].'],
      );
      expect(a.searchQuery, contains('暑い'));
      expect(ids(a), isNot(contains(heatLineId)));
    });

    test('reads the cold words in the translation when only the question '
        'matches the heat line', () async {
      final a = await ask(
        'Unconscious after a night outside, hot tent ok?',
        lang: 'en',
        replies: ['低体温症で倒れた人をテントに入れる？', 'Call an ambulance [1].'],
      );
      expect(
        matchingLines(guide.alerts, [a.question]).map((l) => l.id),
        contains(heatLineId),
      );
      expect(ids(a), isNot(contains(heatLineId)));
    });

    test(
      'to a question whose only line is hidden is not the app help',
      () async {
        const q = '寒くて意識がない。暑い部屋に移す？ベースのQRコードを読み取ってつなぐ方法は？';
        final help = KnowledgePackage.open('assets/help/app.help.sqlite');
        expect(isAppQuestion(q), isTrue);
        expect(Retriever(help).search(q), isNotEmpty);
        final a = await ask(q, from: heatOnly, help: help);
        expect(a.alerts, isEmpty);
        expect(
          a.hits.map((h) => h.passage.source.publisher),
          isNot(contains('Lychnion')),
        );
      },
    );
  });
}
