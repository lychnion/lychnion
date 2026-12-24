import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/knowledge/water_text.dart';
import 'package:lychnion/knowledge/water_total.dart';

import 'support/fake_llm.dart';

void main() {
  final pkg = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');
  final aid = KnowledgePackage.open(
    'assets/packages/intl.firstaid.basics.sqlite',
  );
  final guide = pkg.passages.firstWhere((p) => p.text.contains('1人1日3リットル'));
  final army = aid.passages.firstWhere((p) => p.text.contains('3.5リットル'));

  Passage page(
    String text, {
    String region = 'JP',
    String? en,
    String heading = 'h',
  }) => Passage(
    900,
    Source('s', 't', 'p', '', '', '', region: region),
    heading,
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
      ('4人で3日分のお水を教えてください', '3x4x3=36'),
      ('4人家族で災害に備えます。飲み水は3日分でどれくらい必要ですか？', '3x4x3=36'),
      ('Water for thirty five people for 3 days?', '3x35x3=315'),
      ('Water for twenty-two people for 3 days?', '3x22x3=198'),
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
      // Several groups.
      '2世帯で各4人、3日分の水は？',
      '4人の家族が3組、3日分の水は？',
      '4人ずつ3班で3日分の水は？',
      '4人のグループが5つ、3日分の水は？',
      '1グループ10人が8グループで3日分の水は？',
      '30人のクラス2つで3日分の水は？',
      'Water for 3 groups of 10 people for 3 days?',
      'Water for 2 families of 4 for 3 days?',
      'Water for two families of four people for 3 days?',
      'Water for 4 people each in 3 tents for 3 days?',
      // Parts of a number.
      'Water for two hundred people for 3 days?',
      'Water for a hundred and four people for 3 days?',
      'Water for four people for 1.5 days?',
      'Water for four people for a week and a half?',
      'Water for 12345 people for 3 days?',
      '12345人で3日分の水は？',
      '1.5人で3日分の水は？',
      '1,004人で3日分の水は？',
      // People on top.
      'Water for 4 people and grandma for 3 days?',
      'Water for 4 people plus my wife for 3 days?',
      'Water for 4 people and also me for 3 days?',
      'Water for 4 people and my elderly father for 3 days?',
      'Water for our 4 person household and my mum for 3 days?',
      'Water for my family and 4 people for 3 days?',
      'Water for 4 people, and my family, for 3 days?',
      'Water for 4 people and for my family for 3 days?',
      'Water for 4 other people for 3 days?',
      'How much water for four people and a baby for 3 days?',
      'How much water for four people and me for 3 days?',
      'I am with 4 people. How much water for 3 days?',
      'Family of four plus two guests, water for 3 days?',
      '4人家族と祖母、3日分の水は？',
      '4人、それに祖母、3日分の水は？',
      '4人家族。祖母も一緒です。3日分の水は？',
      '私を入れずに4人、3日分の水は？',
      '大人2人と子ども2人で3日分の水は？',
      '大人4人とお年寄り2人、3日分の水は？',
      '私と友達3人で3日分の水は？',
      '家族4人、あと2人来ます。3日分の水は？',
      '4人と犬1匹、3日分の水は？',
      'Water for two adults and two children for three days?',
      // Children and other needs.
      '赤ちゃんと夫婦の3人、水は何日分必要？',
      '1歳の子と夫婦の3人で3日分の水は？',
      '3歳児を含む4人で3日分の水は？',
      'Water for formula for 4 people for 3 days?',
      'Water to clean wounds for 4 people for 3 days?',
      'Water for 4 people with heat stroke for 3 days?',
      'ミルクの水は4人で3日分どれくらい？',
      '歯磨きの水は4人で3日分どれくらい？',
      'お米を炊く水は4人で3日分どれくらい？',
      '熱中症の4人、3日分の水は？',
      '経口補水液は4人で3日分、水はどれくらい？',
      '傷を洗う水は4人で3日分どれくらい？',
      '水は足りてます。食料は4人で3日分どれくらい？',
      'トイレを流す水は4人で3日分どれくらい？',
      '4人3日分の生活用水は？',
      '川の水を4人で3日飲むにはどれくらい必要？',
      '4人で3日のハイキングに水はどれくらい？',
      '4人家族の3日分の食料は何が必要？',
      'How much water to flush the toilet for four people for three days?',
      'How much water for four people on a three day hike?',
      'What food and water do four people need for three days?',
      'How much water do 4 soldiers need for 3 days?',
      // A date, or a time that is not the one asked for.
      '7日は4人で集まります。水はどれくらい必要？',
      '10日の地震で4人、水はどれくらい必要？',
      '7日に4人で集まります。水はどれくらい必要？',
      '4人です。水は3日前に買ったけど足りる？',
      'We are four people. I bought water 3 days ago, is it enough?',
      // How many days, not how much.
      '4人家族で水は何日分必要？',
      // Hours and months: no line, not one per day.
      '4人で72時間分の水は？',
      'Water for four people for 72 hours?',
      'Water for 4 people for 72h?',
      'Water for 4 people, 3d?',
      '4人で1か月分の水は？',
      'Water for four people for a month?',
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
      // Absurd sizes.
      '5000人で3日分の水は？',
      '4人で365日分の水は？',
      '0人で3日分の水は？',
      // Numbers that count something else.
      '3人死亡。水は3日分必要？',
      '3 people died. How much water for 3 days?',
      '4人用テントで3日、水はどれくらい？',
      '四日市市です。4人で3日分の水は？',
    ]) {
      test(q, () => expect(sum(q), isNull));
    }

    test('the same words without the trap give a sum', () {
      expect(sum('4人で3日分の水は？'), '3x4x3=36');
      expect(sum('Water for 4 people for 3 days?'), '3x4x3=36');
      expect(sum('水はどれくらい必要？4人です。'), '3x4=12 a day');
    });

    test('a question longer than 200 characters', () {
      const q = 'Water for 4 people for 3 days?';
      expect(sum(q.padRight(200)), '3x4x3=36');
      expect(sum(q.padRight(201)), isNull);
    });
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
      for (final text in [
        '飲料水は1人1日3リットルまで',
        '飲料水は1人1日3リットル以上',
        '飲料水は1人1日3リットルでは足りません',
        '子どもの飲料水は1人1日2リットル',
        '飲料水は1人1日1リットル',
        '飲料水は1人1日6リットル',
      ]) {
        expect(sum(ja, from: [page(text)]), isNull, reason: text);
      }
      for (final text in [
        'Drink up to 3 litres per person per day',
        'Drinking water: not 3 litres per person per day',
        'Drinking water for a child: 2 litres per person per day',
      ]) {
        expect(sum(en, from: [page(text)]), isNull, reason: text);
      }
    });

    test('not under a heading for children', () {
      const text = '飲料水は1人1日2リットル';
      expect(sum(ja, from: [page(text)]), '2x4x3=24');
      expect(sum(ja, from: [page(text, heading: '乳幼児の備え')]), isNull);
    });

    test('in the new guide\'s line', () {
      const text =
          '飲料水 3日分（1人1日3リットルが目安）\n'
          '※大規模災害発生時には、「1週間分」の備蓄が望ましいとされています。';
      expect(sum(ja, from: [page(text)]), '3x4x3=36');
    });
  });

  group('other amounts in the AI\'s text', () {
    String shown(String q, String text, {bool done = true}) {
      final w = WaterTotal.of(
        q,
        [Hit(guide, 1)],
        lang: questionLanguage(q),
        userRegion: 'JP',
      )!;
      return withoutWrongAmounts(
        text,
        w,
        passages: [guide.text],
        noSource: AnswerTexts.allNoSource,
        done: done,
      );
    }

    const en = 'How much water for four people for three days?';
    const ja = '4人で3日分の水はどれくらい？';
    const bottles =
        'I live alone. How many 2 litre bottles of water for 3 days?';

    group('stays', () {
      for (final (q, text) in [
        (en, 'It is 3 litres per person per day. You need 36 litres.'),
        (en, 'That is 12 litres per day.'),
        (en, 'Each person needs 9 litres.'),
        (en, 'That is 9.5 gallons.'),
        (en, r'$4 \times 3 = 12$, $12 \times 3 = 36$ litres.'),
        (ja, '1人1日3リットルです。合計は36リットルです。'),
        (ja, '1日12リットル、3日で36リットルです。'),
        (ja, '1週間なら84リットルです。'),
        // Advice and warnings, whatever they name.
        (ja, '脱水になるので、飲む量を減らすことはできません。'),
        (ja, '資料の量より減らすことはできません。'),
        (en, 'Never drink less than the amount above, even if you are short.'),
        (en, 'Do not drink flood water, however much you have.'),
        (en, 'The sources do not give an amount for heat, but drink more.'),
        (en, 'Do not wait. Store water.'),
        (ja, '保存の方法は資料に記載されていません。'),
        // No fragments.
        (en, 'Store approx. 36 litres. Use containers, e.g. 2 litre bottles.'),
        (en, '1. Store water.\n2. Keep it cool.'),
      ]) {
        test(text, () => expect(shown(q, text), text));
      }
    });

    group('goes', () {
      for (final (q, text, left) in [
        (en, 'You need twelve liters. Store it.', 'Store it.'),
        (en, 'You need approx. 12 litres. Store it.', 'Store it.'),
        (en, 'You need **12** litres. Store it.', 'Store it.'),
        (en, r'This is $12$ litres.', ''),
        (en, 'You need 12 liters of drinking water for three days.', ''),
        (en, '4 × 3 = 12. Store it.', 'Store it.'),
        (en, 'They need nine hundred liters. Store it.', 'Store it.'),
        (en, 'Soldiers need 3.5 liters. Store it.', 'Store it.'),
        (en, 'You need 12000 ml.', ''),
        (en, 'You need 3 gallons in total.', ''),
        (en, '1. You need 12 litres.\n2. Keep it cool.', '2. Keep it cool.'),
        (en, '**Total: 12 litres.** Store it.', 'Store it.'),
        (ja, '1人1日3リットルです。合計は12リットルです。', '1人1日3リットルです。'),
        (ja, '**12**リットルです。', ''),
        (ja, '合計：**12**L', ''),
        (ja, '12リッター必要です。', ''),
        (ja, '合計は十二リットルです。', ''),
        (ja, '4人で3日分必要な量は資料に記載されていません。備えましょう。', '備えましょう。'),
        (ja, '資料に答えがありません。水を備えましょう。', '水を備えましょう。'),
        (en, 'The sources do not state the total amount.', ''),
        (
          bottles,
          'You need 9 litres. That is 4 bottles.',
          'You need 9 litres.',
        ),
        (bottles, 'That is four 2-litre bottles.', ''),
        (
          bottles,
          'That is five 2-litre bottles.',
          'That is five 2-litre bottles.',
        ),
      ]) {
        test('$text -> $left', () => expect(shown(q, text), left));
      }
    });

    test('an amount from the question is not one the sources give', () {
      expect(
        shown(bottles, 'You need 2 litres in total. Store it.'),
        'Store it.',
      );
    });

    test('while words arrive, a sentence shows when it is complete', () {
      expect(shown(en, 'Keep water. You need 12', done: false), 'Keep water.');
      expect(shown(ja, '備えましょう。合計は12', done: false), '備えましょう。');
      expect(shown(ja, '合計は', done: false), '');
    });

    test('a text over 4,000 characters is shown as it is', () {
      final long = 'You need 12 litres. ${'x' * 4000}';
      expect(shown(en, long), long);
    });

    test('long input is quick', () {
      final w = WaterTotal.of(en, [Hit(guide, 1)], lang: 'en')!;
      for (final junk in [
        '1' * 20000,
        '1,111' * 4000,
        '一' * 20000,
        'one ' * 5000,
        '1 ' * 10000,
        'L' * 20000,
        '4人' * 10000,
        '**' * 10000,
        ' ' * 20000,
      ]) {
        final short = junk.substring(0, maxFilteredText);
        final time = Stopwatch()..start();
        sum('$junk人で3日分の水は？');
        sum('4人で3日分の水は？', from: [page('飲料水 $junk')]);
        withoutWrongAmounts(junk, w, passages: [guide.text]);
        withoutWrongAmounts(short, w, passages: [junk]);
        expect(
          time.elapsedMilliseconds,
          lessThan(100),
          reason: junk.substring(0, 8),
        );
      }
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
