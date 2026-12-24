import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/knowledge/water_total.dart';

import 'support/fake_llm.dart';

void main() {
  final pkg = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');
  final aid = KnowledgePackage.open(
    'assets/packages/intl.firstaid.basics.sqlite',
  );
  final guide = pkg.passages.firstWhere((p) => p.text.contains('1人1日3リットル'));
  final army = aid.passages.firstWhere((p) => p.text.contains('3.5リットル'));

  Passage page(String text, {String region = 'JP', String? en}) => Passage(
    900,
    Source('s', 't', 'p', '', '', '', region: region),
    'h',
    text,
    texts: {if (en != null) 'en': ('h', en)},
  );

  /// '3x4x3=36', '3x3=9 a day', or null.
  String? sum(String q, {List<Passage>? from, String region = 'JP'}) {
    final w = WaterTotal.of(
      q,
      [
        for (final p in from ?? [guide]) Hit(p, 1),
      ],
      lang: questionLanguage(q),
      userRegion: region,
    );
    if (w == null) return null;
    final days = w.days;
    return days == null
        ? '${w.rate}x${w.people}=${w.total} a day'
        : '${w.rate}x${w.people}x$days=${w.total}';
  }

  group('people and days', () {
    for (final (q, want) in [
      ('4人で3日分の水はどれくらい？', '3x4x3=36'),
      ('４人で３日分の水はどれくらい？', '3x4x3=36'),
      ('四人で三日分の水はどれくらい？', '3x4x3=36'),
      ('4人3日分の水', '3x4x3=36'),
      ('水の備蓄 6人 7日', '3x6x7=126'),
      ('2人で1週間分の水は何リットル？', '3x2x7=42'),
      ('ふたりで二週間の飲み水はどのくらい必要？', '3x2x14=84'),
      ('家族5人、3日分の飲料水は？', '3x5x3=45'),
      ('4人家族です。飲料水は3日間でどれだけ必要ですか', '3x4x3=36'),
      ('1人で3日だと水は何本？2リットルのペットボトルで', '3x1x3=9'),
      ('一人暮らしの水の備蓄、1週間分は？', '3x1x7=21'),
      ('停電と断水が3日続いています。家族4人です。飲み水はどれくらい必要ですか？', '3x4x3=36'),
      ('10人で3日間避難します。水はどれくらい要りますか？', '3x10x3=90'),
      ('避難所に二十五人、水は3日分でどれだけ必要？', '3x25x3=225'),
      ('震度6の地震に備えて、4人で3日分の水は？', '3x4x3=36'),
      ('10リットルの水で足りる？4人で3日', '3x4x3=36'),
      ('1人1日の量で、4人家族3日分の水は？', '3x4x3=36'),
      ('四日市市です。4人で3日分の水は？', '3x4x3=36'),
      ('How much water for four people for three days?', '3x4x3=36'),
      ('Water for 4 people for 3 days', '3x4x3=36'),
      ('water storage 6 people 7 days', '3x6x7=126'),
      ('How many litres of water for two people for a week?', '3x2x7=42'),
      ('Drinking water for a family of five for three days?', '3x5x3=45'),
      ('We are five. How much water for 3 days?', '3x5x3=45'),
      ('There are four of us. How much water for 2 weeks?', '3x4x14=168'),
      ('How much water does a 4-person household need for 3 days?', '3x4x3=36'),
      (
        'I live alone. How many 2 litre bottles of water for three days?',
        '3x1x3=9',
      ),
      (
        'The water has been off for three days. We are four people. '
            'How much drinking water do we need?',
        '3x4x3=36',
      ),
      (
        'Ten people will shelter for three days. How much water do we need?',
        '3x10x3=90',
      ),
      ('A three-day water supply for four people?', '3x4x3=36'),
    ]) {
      test(q, () => expect(sum(q), want));
    }
  });

  group('people without days: an amount per day', () {
    for (final (q, want) in [
      ('災害用の水、3人家族で何リットル？', '3x3=9 a day'),
      ('4人だと1日に水は何リットル必要？', '3x4=12 a day'),
      ('4人家族で水は何日分必要？', '3x4=12 a day'),
      (
        'How many litres of water should a family of three keep for a disaster?',
        '3x3=9 a day',
      ),
      ('How much water a day do four people need?', '3x4=12 a day'),
    ]) {
      test(q, () => expect(sum(q), want));
    }
  });

  group('nothing rather than a guess', () {
    for (final q in [
      // No people, or nothing to add up.
      '飲み水はどれくらい必要？',
      '3日分の水はどれくらい？',
      'How much water for three days?',
      '1人1日の水の量は？',
      '１人１日の水の量は？',
      'How much water per person per day?',
      'How much water does one person need?',
      // Not drinking water, or another need.
      'トイレを流す水は4人で3日分どれくらい？',
      '4人3日分の生活用水は？',
      '川の水を4人で3日飲むにはどれくらい必要？',
      '4人で3日のハイキングに水はどれくらい？',
      '4人家族の3日分の食料は何が必要？',
      '断水が3日。4人です。どれくらい続く？',
      '洪水で4人が3日孤立、何が必要？',
      'How much water to flush the toilet for four people for three days?',
      'How much water for four people on a three day hike?',
      'What food do four people need for three days?',
      'How much water do 4 soldiers need for 3 days?',
      // Mixed groups and people on top.
      '大人2人と子ども2人で3日分の水は？',
      '赤ちゃんと夫婦の3人、水は何日分必要？',
      '大人4人とお年寄り2人、3日分の水は？',
      '私と友達3人で3日分の水は？',
      '家族4人、あと2人来ます。3日分の水は？',
      '4人と犬1匹、3日分の水は？',
      'Water for two adults and two children for three days?',
      'How much water for four people and a baby for 3 days?',
      'How much water for four people and me for 3 days?',
      'I am with 4 people. How much water for 3 days?',
      'Family of four plus two guests, water for 3 days?',
      // Ranges and vague numbers.
      '4、5人で3日分の水は？',
      '4人で3〜4日分の水は？',
      '4人で3~4日分の水は？',
      '4人で3日か4日分の水は？',
      '4人以上で3日分の水は？',
      '数人で3日分の水は？',
      '4人で数日分の水は？',
      '4人で3日分と1週間分の水は？',
      'Water for 4 or 5 people for 3 days?',
      'Water for 4-5 people for 3 days?',
      'Water for four people for 3 to 5 days?',
      'Water for four people for a few days?',
      'Water for four people for 1.5 days?',
      'Water for twenty-five people for 3 days?',
      'Water for two hundred people for 3 days?',
      'Water for four people for a week and a half?',
      // Other times, absurd sizes.
      '4人で1か月分の水は？',
      '4人で72時間分の水は？',
      'Water for four people for a month?',
      'Water for four people for 72 hours?',
      '5000人で3日分の水は？',
      '4人で365日分の水は？',
      '0人で3日分の水は？',
      // Numbers that count something else.
      '3人死亡。水は3日分必要？',
      '3 people died. How much water for 3 days?',
      '4人用テントで3日、水はどれくらい？',
      '4人です。水は3日前に買ったけど足りる？',
      'We are four people. I bought water 3 days ago, is it enough?',
    ]) {
      test(q, () => expect(sum(q), isNull));
    }
  });

  group('the figure', () {
    const ja = '4人で3日分の水はどれくらい？';
    const en = 'How much water for four people for three days?';

    test('is read from the passage, not known to the app', () {
      expect(sum(ja, from: []), isNull);
      expect(sum(ja, from: [page('飲料水を備蓄しましょう。')]), isNull);
      expect(sum(ja, from: [page('飲料水は一人一日２．５リットルが目安')]), '2.5x4x3=30');
      expect(
        sum(
          en,
          from: [page('x', en: 'Drinking water: 2 liters a person a day.')],
        ),
        '2x4x3=24',
      );
    });

    test('never from a source from abroad, such as the US Army', () {
      expect(sum(ja, from: [army]), isNull);
      expect(sum(en, from: [army]), isNull);
      expect(sum(en, from: [army, guide]), '3x4x3=36');
      const text = 'Drinking water: 4 litres per person per day';
      expect(sum(en, from: [page(text, region: 'US')]), isNull);
      expect(
        sum(
          en,
          from: [page(text, region: 'US')],
          region: 'US-CA',
        ),
        isNotNull,
      );
      expect(sum(en, region: 'US-CA'), isNull);
    });

    test('not water for daily use, a range, or two different figures', () {
      expect(sum(ja, from: [page('生活用水は1人1日20リットル')]), isNull);
      expect(sum(ja, from: [page('飲料水は1人1日2~3リットル')]), isNull);
      expect(
        sum(en, from: [page('Drink 2 to 3 litres per person per day')]),
        isNull,
      );
      expect(sum(ja, from: [guide, page('飲料水は1人1日2リットル')]), isNull);
    });
  });

  group('other amounts in the AI\'s text', () {
    String shown(String q, String text, {bool done = true}) {
      final hits = [Hit(guide, 1), Hit(army, 1)];
      return WaterTotal.of(
        q,
        hits,
        lang: questionLanguage(q),
      )!.withoutOtherTotals(
        text,
        q,
        hits,
        lang: questionLanguage(q),
        done: done,
      );
    }

    const en = 'How much water for four people for three days?';
    const ja = '4人で3日分の水はどれくらい？';

    test('a wrong total goes, the guide\'s figure and the total stay', () {
      expect(
        shown(en, 'It is 3 litres per person per day. You need twelve liters.'),
        'It is 3 litres per person per day.',
      );
      expect(
        shown(en, 'You need 36 litres. Keep more.'),
        'You need 36 litres. Keep more.',
      );
      expect(
        shown(en, r'That is $4 \times 3$ litres. This is $12$ litres.'),
        r'That is $4 \times 3$ litres.',
      );
      expect(shown(ja, '1人1日3リットルです。合計は12リットルです。'), '1人1日3リットルです。');
      expect(shown(ja, '合計は十二リットルです。'), '');
    });

    test('so does an amount in words that the app cannot read', () {
      expect(
        shown(en, 'They need nine hundred liters. Store it.'),
        'Store it.',
      );
      expect(shown(en, 'That is four and a half 2-liter bottles.'), '');
      expect(shown('4人で3日、水は何リットル？', '何リットルでも'), '');
    });

    test('the amount for soldiers goes too', () {
      expect(shown(en, 'Soldiers need 3.5 liters. Store it.'), 'Store it.');
    });

    test('a wrong number of bottles goes', () {
      const q = '1人で3日だと水は何本？2リットルのペットボトルで';
      expect(shown(q, '3日で9リットルです。2リットルのペットボトルで4本です。'), '3日で9リットルです。');
      const e = 'I live alone. How many 2 litre bottles of water for 3 days?';
      expect(
        shown(e, 'You need 9 litres. That is 4 bottles.'),
        'You need 9 litres.',
      );
      expect(shown(e, 'That is four 2-litre bottles.'), '');
    });

    test('"the sources give no amount" goes, other gaps stay', () {
      expect(shown(ja, '目安は3リットルです。4人で3日分必要な量は資料に記載されていません。'), '目安は3リットルです。');
      expect(shown(ja, '資料には具体的な水量についての記載はありません。'), '');
      expect(shown(ja, '保存の方法は資料に記載されていません。'), isNotEmpty);
      expect(shown(en, 'The sources do not state the total amount.'), '');
      expect(
        shown(en, 'Do not wait. Store water.'),
        'Do not wait. Store water.',
      );
    });

    test('while words arrive, a sentence shows when it is complete', () {
      expect(shown(en, 'Keep water. You need 12', done: false), 'Keep water.');
      expect(shown(ja, '備えましょう。合計は12', done: false), '備えましょう。');
    });
  });

  group('the prompt', () {
    Future<String> prompt(String q) async {
      final llm = FakeLlm();
      final a = GroundedAnswer(q, lang: 'ja');
      await GroundedAnswerer(llm, pkg).answer(a, () {});
      expect(a.hits, isNotEmpty);
      // What every question's prompt was before the sum, to the byte.
      final before = StringBuffer('資料:\n');
      for (final (i, h) in a.hits.indexed) {
        final p = h.passage;
        before.write(
          '[${i + 1}] ${p.source.publisher}「${p.source.title}」'
          '${p.heading.isEmpty ? '' : ' / ${p.heading}'}\n${p.text}\n\n',
        );
      }
      final sent = llm.prompt!;
      expect(sent, startsWith('$before'));
      return sent.substring('$before'.length);
    }

    test('other questions: unchanged', () async {
      for (final q in ['津波は一回だけですか？', '飲料水の備蓄はどれくらい必要？']) {
        expect(await prompt(q), '質問: $q\n');
      }
    });

    test('with a sum: given as a fact to repeat', () async {
      const q = '飲料水の備蓄は4人で3日分だとどれくらい必要？';
      final rest = await prompt(q);
      expect(rest, startsWith('4人の3日分の飲料水は、1人1日3リットルとして、36リットルです。'));
      expect(rest, endsWith('\n\n質問: $q\n'));
    });

    test('in English, with and without days', () {
      String? fact(String q) =>
          WaterTotal.of(q, [Hit(guide, 1)], lang: 'en')?.forModel('en');
      expect(
        fact('Water for 1 person for 3 days'),
        startsWith('1 person needs 9 litres of drinking water for 3 days, '),
      );
      expect(
        fact('How much water for a family of three?'),
        startsWith('3 people need 9 litres of drinking water a day, '),
      );
    });
  });
}
