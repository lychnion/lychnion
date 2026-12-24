import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/base/base_client.dart';
import 'package:lychnion/base/base_protocol.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/knowledge/water_question.dart';
import 'package:lychnion/knowledge/water_total.dart';

import 'support/fake_llm.dart';
import 'support/water_questions.dart';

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
      ('4人で3日分のお水の量を教えてください', '3x4x3=36'),
      ('4人家族で災害に備えます。飲み水は3日分でどれくらい必要ですか？', '3x4x3=36'),
      ('Water for four people,3 days?', '3x4x3=36'),
      ('Water for four people for 3-day supply', '3x4x3=36'),
      ('4人で1日分の水は？', '3x4x1=12'),
      ('We’re four. How much water for 3 days?', '3x4x3=36'),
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
      'Water for four people for .5 days?',
      'Water for four people,.5 days?',
      '4ひとりで3日分の水は？',
      '四ふたりで3日分の水は？',
      '三四人で3日分の水は？',
      '一一人で3日分の水は？',
      // Two numbers of people, or a time next to "a day".
      '4人、2人で3日分の水は？',
      'We are four. I live alone. Water for 3 days?',
      'How much water a day for 4 people for 3 days?',
      // Not about water, by what it says.
      '4人で3日分はどれくらい？',
      '4人で0日分の水は？',
      '7日は4人です。水はどれくらい必要？',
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
      '4人で36時間分の水は？',
      'Water for four people for 36 hours?',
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

  group('a question for something else', () {
    for (final q in [
      'We have water. Should we evacuate? There are 4 of us.',
      'Should we evacuate? We have water for 4 people',
      'Can we drink the water during a blackout? family of 4',
      'What should we do? We are 4, we need water',
      'Can we keep the water for a week? family of 4',
      'Will the water keep for a week? family of 4',
      '4人で地震のとき水はすべき？',
      '4人の水はペットボトルでいいですか',
      '4人です。水はあれば避難しますか',
      'Should we drink the water? We are 4.',
      'Can I drink the water? I live alone, for 3 days',
      'can the 4 of us drink the water',
      'Should we get the water? family of 4',
      'Can 4 people stay at home if we have water?',
      '4人ですが水はいいですか',
      '4人の水は非常用でいいですか',
      '4人家族、水は避難所でいいですか',
      // Not a phrase only, but nothing asks how much.
      'We need water for 4 people for 3 days',
      '4人で3日分の水を教えてください',
      '4人で3日分の水は必要ですか？',
      '4人で3日分の水の量は必要ですか？',
      '4人です。水が3日分です。',
      'Water for 4 people is needed?',
      // How long, how many days, how often.
      'How long can we keep water for 4 people?',
      'How long does water for 4 people keep?',
      'How many days does it keep, water for 4 people?',
      'How many days of water for 4 people?',
      '水は何日もちますか、4人です',
      '4人の水はどれくらいもちますか',
      '4人の水はどれくらいの期間もつ？',
      '4人です。水はどれくらいしたら買い替える？',
      '避難生活はどれくらいですか。4人の水です。',
      // The price.
      'How much does water for 4 cost?',
      'How much is water for 4 people for 3 days?',
      'How much money for water for 4 people for 3 days?',
      '4人分の水はいくら',
      '4人で3日分の水はいくらですか？',
      // What there is, not what is needed.
      'How much water do we have for 4 people?',
      'How much water do 4 people get at a shelter?',
      '避難所に水はどれくらいありますか、4人です',
      // Water, and how much of something else.
      'We are 4. We have water. How much food do we need?',
      'How many bottles do 4 people need?',
      // A second question next to the right one.
      'Should we evacuate? How much water for 4 people for 3 days?',
      'We are 4? How much water for 3 days?',
      'How much water for 4 people? How much water for 3 days?',
      '4人で避難しますか、水はどれくらい必要ですか',
      '4人です。避難所でいいですか、水はどれくらい必要ですか',
      '4人です。水はどれくらい必要で、避難所でいいですか',
      '4人です。水はどれくらい必要で、避難しますか',
      '4人です。水があればどれくらい必要ですか',
      '4人分の水、断水はどれくらい？',
      '4人です。断水はどれくらい？',
      '4人分の水です。断水中、どれくらい？',
      'How much water for 4 people and my family?',
      'I am with 4 people, how much water for 3 days?',
      '夫婦4人の水はどれくらい？',
      '4人の避難所の備蓄の水はどれくらい',
      '4人です。水はどれくらい必要で、避難所ですか',
      'I would like to know how much water we have for 4 people',
    ]) {
      test(q, () => expect(sum(q), isNull));
    }

    test('still a sum: what to keep, store, drink or have', () {
      for (final (q, want) in [
        ('How much water should we keep? We are 4.', '3x4=12 a day'),
        ('How much water should 4 people store?', '3x4=12 a day'),
        ('How much water should 4 people drink a day?', '3x4=12 a day'),
        ('We are 4. How much water should we have?', '3x4=12 a day'),
        ('How much water do 4 people need to drink?', '3x4=12 a day'),
        ('What amount of water do 4 people need?', '3x4=12 a day'),
        ('4人で水はどれくらいあればいいですか？', '3x4=12 a day'),
        ('4人で3日分、水は何本あればいい？', '3x4x3=36'),
        ('4人家族の水、3日分', '3x4x3=36'),
        ('4人です。3日分の水をどれくらい備蓄すればいいですか', '3x4x3=36'),
        ('4人で3日分の水は何リットル必要か教えてください', '3x4x3=36'),
        ('Family of 4. Water for 3 days?', '3x4x3=36'),
      ]) {
        expect(sum(q), want, reason: q);
      }
    });

    test('no mix of known words without "how much" gives a sum', () {
      // Two of the words, around the plain parts of a question.
      const en = [
        'should we', 'can we', 'will', 'do', 'is', 'are', 'we have', 'i', //
        'we need', 'need', 'enough', 'keep', 'store', 'drink', 'get', 'buy',
        'if', 'so', 'to', 'please', 'required', 'recommended', 'evacuate',
        'at home', 'in total', 'during a blackout', 'after an earthquake',
        'we are', 'hello', 'tell me', 'bottles', '2 litre bottles',
      ];
      const ja = [
        '必要', 'いる', '用意', '準備', 'すべき', 'しておけば', 'いい', 'いいですか', //
        'ですか', 'ますか', 'です', 'あれば', 'なら', 'だと', 'に', 'は', 'が', 'を', 'か',
        '避難所', '避難します', '自宅', 'とき', '場合', 'ペットボトル', '停電', '地震',
        '買う', '最低', '教えて', '量', '目安',
      ];
      final wrong = <String>[];
      for (final a in en) {
        for (final b in en) {
          for (final q in [
            '$a $b water for 4 people for 3 days?',
            '$a the water $b for a family of 4?',
            'We are 4. $a water $b?',
            '$a $b? Water for 4 people.',
          ]) {
            if (sum(q) != null) wrong.add(q);
          }
        }
      }
      for (final a in ja) {
        for (final b in ja) {
          for (final q in [
            '4人の水は$a$b？',
            '4人で$a水は$b？',
            '4人です。$a水$b？',
            '$a$b。4人で3日分の水',
          ]) {
            if (sum(q) != null) wrong.add(q);
          }
        }
      }
      // These ask for the amount itself.
      wrong.removeWhere(RegExp(r'(?:量|目安)(?:は|教えて)?？$').hasMatch);
      expect(wrong, isEmpty);
    });
  });

  test('natural questions for an amount: the right people and days', () {
    for (final (q, people, days) in asksForAmount) {
      final want = (people: people, days: days);
      expect(readWaterQuestion(q), want, reason: q);
    }
  });

  test('natural questions without a sum', () {
    for (final q in noAmount) {
      expect(readWaterQuestion(q), isNull, reason: q);
    }
    // These may get one, but never a wrong one.
    for (final (q, people, days) in asksForAmountNotRead) {
      final want = (people: people, days: days);
      expect(readWaterQuestion(q), anyOf(isNull, want), reason: q);
    }
  });

  group('a figure the app cannot read stops the sum', () {
    const ja = '4人で3日分の水はどれくらい？';
    for (final (text, heading) in [
      ('飲料水は1人1日6リットル', ''),
      ('飲料水は1人1日4〜6リットル', ''),
      ('飲料水は、夏は1人1日4リットル', ''),
      ('飲料水は1人1日最低4リットル', ''),
      ('飲み水は一人一日四リットル', ''),
      ('夏は1人1日4リットル', '飲料水'),
      ('飲料水\n夏は1人1日4L', ''),
      ('飲料水は1人1日1500ml', ''),
      ('In summer, drink 4 litres per person per day', ''),
      ('飲料水は1人につき4リットル/日', ''),
      ('飲料水は1人4リットル／日', ''),
      ('飲料水は1日あたり、大人4リットル', ''),
      ('Drinking water: 7 pints per person per day', ''),
      ('Drinking water: one gallon per person per day', ''),
      ('高齢者の飲料水は1人1日2リットル', ''),
      ('飲料水は1人1日3リットル', '乳幼児'),
      ('水を備えます。\n飲料水は1人1日3リットル', '乳幼児'),
      ('赤ちゃんには次の量です。\n飲料水は1人1日3リットル', ''),
      ('水を備えます。\n夏は1人1日4リットル', '飲料水'),
      ('乳幼児の場合\n水を備えます。\n飲料水は1人1日3リットル', ''),
      (
        '## For babies\nStore it cool.\nDrinking water: 3 litres per person per day',
        '',
      ),
    ]) {
      test('$heading $text', () {
        final other = page(text, heading: heading);
        expect(sum(ja, from: [guide, other]), isNull);
        expect(sum(ja, from: [other, guide]), isNull);
        // From abroad it is left out, and changes nothing.
        final abroad = page(text, heading: heading, region: 'US');
        expect(sum(ja, from: [abroad, guide]), '3x4x3=36');
      });
    }

    test('in the text shown or in the original', () {
      const plain = '飲料水は1人1日3リットル';
      const summer = 'In summer, drink 4 litres per person per day';
      const en = 'How much water for 4 people?';
      expect(
        sum(
          en,
          from: [
            guide,
            page(plain, en: summer),
          ],
        ),
        isNull,
      );
      expect(
        sum(
          en,
          from: [
            guide,
            page('夏の$plain', en: 'Water'),
          ],
        ),
        isNull,
      );
    });

    test('other amounts do not', () {
      for (final text in [
        '生活用水は1人1日20リットル',
        '飲料水は2リットルのペットボトルで備えましょう',
        '飲料水は1人1日3リットル',
      ]) {
        expect(sum(ja, from: [guide, page(text)]), '3x4x3=36', reason: text);
      }
      expect(sum(ja, from: [guide, army]), '3x4x3=36');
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

    group('only from a line that says nothing else', () {
      for (final (text, plain) in [
        ('飲料水 3日分（1人1日3リットルが目安）', true),
        ('飲料水は、大人1人1日当たり約3リットルが必要とされています。', true),
        (
          'Drinking water for 3 days (a guide is 3 litres per person per day)',
          true,
        ),
        ('Store about 3 litres of drinking water per person per day.', true),
        ('飲料水は1人1日2リットル', true),
        ('飲料水は1人1日3ℓ', true),
        ('飲料水は1人1日5リットル', true),
        // Two amounts, or an amount for another purpose.
        ('飲料水は1人1日2リットル、調理用に1リットル', false),
        ('飲むだけなら1人1日2リットルですが、調理を含めると3リットル', false),
        ('飲料水は1人1日2リットル。調理用に1リットル。', false),
        (
          'Drinking water: 2 litres per person per day for drinking, '
              'plus 2 litres for cooking.',
          false,
        ),
        ('飲料水は1人1日2リットル、1人1日3リットル', false),
        ('飲料水と生活用水は1人1日4リットル', false),
        ('1人1日3リットル', false),
        // Ranges and limits.
        ('飲料水は1人1日2~3リットル', false),
        ('飲料水は1人1日3リットルまで', false),
        ('飲料水は1人1日3リットル以上', false),
        ('飲料水は1人1日1.5リットル', false),
        ('飲料水は1人1日6リットル', false),
        ('飲料水は1人1日12リットル', false),
        ('Drinking water: .5 litres per person per day', false),
        ('Drinking water: 1.5 litres per person per day', false),
        ('飲料水は11人1日3リットル', false),
        ('Drink 2 to 3 litres per person per day', false),
        ('Drink up to 3 litres per person per day', false),
        // Said to be wrong.
        ('飲料水は1人1日2リットルでは少なすぎる', false),
        ('飲料水は1人1日3リットルでは足りません', false),
        ("2 litres of drinking water per person per day isn't enough.", false),
        (
          '2 litres of drinking water per person per day is insufficient',
          false,
        ),
        ('Drinking water: not 3 litres per person per day', false),
        ('Withdrawn: 2 litres of drinking water per person per day', false),
        // For some people only.
        ('高齢者の飲料水は1人1日2リットル', false),
        ('子どもの飲料水は1人1日2リットル', false),
        (
          'Elderly people need 2 litres of drinking water per person per day.',
          false,
        ),
        (
          'For babies:\nAllow 2 litres of drinking water per person per day.',
          false,
        ),
        ('For babies:\nDrinking water: 2 litres per person per day.', false),
        ('高齢者の場合\n\n飲料水は1人1日2リットル', false),
        ('Store food.\nDrinking water: 2 litres per person per day.', true),
      ]) {
        test('$text: ${plain ? 'read' : 'no sum'}', () {
          expect(readWaterRates(text).rates, plain ? hasLength(1) : isEmpty);
        });
      }
    });

    test('not when the heading is about some people only', () {
      const line = '飲料水は1人1日3リットル';
      expect(sum(ja, from: [page(line, heading: '家庭の備蓄')]), '3x4x3=36');
      for (final who in [
        '子ども', '子供', 'こども', '乳児', '幼児', '児童', '赤ちゃん', '3歳まで', //
        '妊婦', '高齢者', 'お年寄り', '老人', '患者', '病人', '障がい者', '兵士', '隊員',
        '作業員', 'ペット', '犬', '猫', '生活用水', 'Babies', 'a baby', 'infants',
        'a child', 'Children', 'kids', 'toddlers', 'pregnant women',
        'nursing mothers', 'Elderly people', 'older people', 'seniors',
        'patients', 'sick people', 'the ill', 'disabled people', 'soldiers',
        'troops', 'workers', 'pets', 'dogs', 'cats',
      ]) {
        expect(
          sum(ja, from: [page(line, heading: who)]),
          isNull,
          reason: who,
        );
        expect(readWaterRates('$who:\n$line').rates, isEmpty, reason: who);
      }
    });

    test('two different figures: no sum', () {
      const two = 'Drinking water: 2 litres per person per day';
      expect(sum(ja, from: [guide, page('飲料水は1人1日2リットル')]), isNull);
      expect(sum(en, from: [page('飲料水は1人1日3リットル', en: two)]), isNull);
      // What is shown must hold the figure.
      expect(sum(en, from: [page('飲料水は1人1日3リットル', en: 'Water')]), isNull);
    });

    test('the published guide, in both languages', () {
      for (final lang in ['ja', 'en']) {
        final read = readWaterRates(guide.textIn(lang));
        expect(read.rates, {300});
        expect(read.other, isFalse);
      }
    });

    test('shown with the shortest passage that has it', () {
      final line = page('飲料水 3日分（1人1日3リットルが目安）');
      for (final hits in [
        [Hit(guide, 1), Hit(line, 1)],
        [Hit(line, 1), Hit(guide, 1)],
      ]) {
        final w = WaterTotal.of(ja, hits, lang: 'ja')!;
        expect(hits[w.passage - 1].passage, line);
      }
    });

    test('long input is quick', () {
      for (final junk in [
        '1' * 20000,
        '一' * 20000,
        'ひとり' * 6000,
        'a ' * 10000,
        '飲料水' * 6000,
      ]) {
        final time = Stopwatch()..start();
        sum('$junk人で3日分の水は？');
        for (final line in ['飲料水 $junk', '飲料水 1人1日3リットル $junk']) {
          expect(readWaterRates(line).rates, isEmpty);
        }
        // Usually a few ms; hours if a pattern backtracks.
        expect(time.elapsed, lessThan(const Duration(seconds: 5)));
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

  group('answered without the model', () {
    Future<(FakeLlm, GroundedAnswer)> ask(String q) async {
      final llm = FakeLlm();
      final a = GroundedAnswer(q);
      await GroundedAnswerer(llm, pkg).answer(a, () {});
      return (llm, a);
    }

    test('a sum: the model is never run, not even to translate', () async {
      for (final (q, sum) in [
        ('飲料水の備蓄は4人で3日分だとどれくらい必要？', '3 L × 4人 × 3日 = 36 L'),
        (
          'How much water for 4 people for 3 days?',
          '3 L × 4 people × 3 days = 36 L',
        ),
        (
          'How much water for a family of four?',
          '3 L × 4 people = 12 L a day\n',
        ),
        ('飲料水の備蓄は4人だとどれくらい必要？', '3 L × 4人 = 1日12 L\n'),
      ]) {
        final (llm, a) = await ask(q);
        expect(llm.prompts, isEmpty, reason: q);
        expect(llm.instructions, isEmpty, reason: q);
        // For older apps asking this base: readable, and cited.
        final p = a.waterPassage!;
        expect(p.text, contains('1人1日3リットル'));
        expect(
          a.text,
          startsWith(
            a.lang == 'ja'
                ? '目安（アプリが計算）: $sum'
                : 'As a guide, calculated by the app: $sum',
          ),
        );
        expect(a.text, contains(p.textIn(a.lang)));
        expect(a.isGrounded, isTrue);
      }
    });

    test('other questions: the model, with the prompt as before', () async {
      for (final q in [
        '津波は一回だけですか？',
        '飲料水の備蓄はどれくらい必要？',
        '飲料水の備蓄は4人と祖母で3日分だと？',
      ]) {
        final (llm, a) = await ask(q);
        // What every question's prompt was before the sum, to the byte.
        final before = StringBuffer('資料:\n');
        for (final (i, h) in a.hits.indexed) {
          final p = h.passage;
          before.write(
            '[${i + 1}] ${p.source.publisher}「${p.source.title}」'
            '${p.heading.isEmpty ? '' : ' / ${p.heading}'}\n${p.text}\n\n',
          );
        }
        expect(llm.prompts, ['$before質問: $q\n']);
        expect(a.text, 'OK');
      }
    });

    test('a question asked after a sum starts from nothing', () async {
      final llm = FakeLlm();
      final answerer = GroundedAnswerer(llm, pkg);
      await answerer.answer(GroundedAnswer('飲料水の備蓄は4人で3日分だとどれくらい？'), () {});
      await answerer.answer(GroundedAnswer('津波は一回だけですか？'), () {});
      expect(llm.instructions, hasLength(1));
      expect(llm.prompts.single, isNot(contains('4人')));
    });

    test('no figure in the guides: translated and asked as before', () async {
      final llm = FakeLlm(['4人で3日分の水は？', 'OK']);
      final a = GroundedAnswer('How much water for 4 people for 3 days?');
      final answerer = GroundedAnswerer(llm, pkg)..userRegion = 'US';
      await answerer.answer(a, () {});
      expect(a.waterTotal, isNull);
      expect(a.searchQuery, '4人で3日分の水は？');
      expect(llm.prompts.first, a.question);
    });

    test('its safety lines stay', () async {
      final own = KnowledgePackage.open(
        'assets/packages/jp.bousai.core.sqlite',
      );
      own.alerts.add(
        Alert(
          'boil',
          guide.source,
          '水は沸かす',
          matchAll: {
            'en': [
              ['earthquake'],
            ],
            'ja': [
              ['地震'],
            ],
          },
        ),
      );
      for (final q in [
        'How much water for 4 people for 3 days after an earthquake?',
        '地震に備えて飲料水の備蓄は4人で3日分だとどれくらい？',
      ]) {
        final a = GroundedAnswer(q);
        await GroundedAnswerer(FakeLlm(), own).answer(a, () {});
        expect(a.waterTotal, isNotNull);
        expect(a.alerts.single.id, 'boil');
      }
    });
  });

  test('a base cannot change the question the phone asked', () async {
    final reply = GroundedAnswer('How much water for 4 people for 3 days?')
      ..hits = [Hit(guide, 1)];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) {
      r.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(answerToWire(reply)));
      unawaited(r.response.close());
    });
    final client = BaseClient('http://127.0.0.1:${server.port}');
    addTearDown(client.close);
    final a = await client.ask('How much water for 5 people for 3 days?');
    expect((a..userRegion = 'JP').waterTotal!.total, '45');
  });
}
