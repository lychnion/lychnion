// "Cool the body" must not show for a person who is cold: with severe
// hypothermia people may say they are hot. The words are kept narrow, so
// that no one with heat stroke loses the line.
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/bundled_packages.dart';
import 'package:lychnion/knowledge/cold_person.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/hybrid_retriever.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/knowledge/subjects.dart';
import 'package:lychnion/llm/local_embedder.dart';
import 'package:lychnion/llm/local_llm.dart';
import 'package:lychnion/util/safe_sqlite.dart';
import 'package:sqlite3/sqlite3.dart' show OpenMode, sqlite3;

import 'support/fake_llm.dart';
import 'support/heat_cold_questions.dart';

/// A search model that finds the same for every question, and refuses one
/// with [tooLong] in it.
class _OneWay implements LocalEmbedder {
  _OneWay(this.tooLong);
  final String? tooLong;
  int asked = 0;

  @override
  String modelName = 'fake.gguf';

  @override
  Future<List<double>> query(String text) async {
    asked++;
    if (tooLong case final t? when text.contains(t)) {
      throw const PromptTooLong('test');
    }
    return [1, 0];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  KnowledgePackage guides({bool hiking = true}) => KnowledgePackage.merge([
    for (final id in [
      'jp.bousai.core',
      'intl.firstaid.basics',
      if (hiking) 'jp.outdoor.hiking',
    ])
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
      '寒いのに本人は暑いと言って意識がもうろうとしている',
      '体温が下がっていて暑いと言う',
      '川に落ちた子どもが暑いと言ってぐったり',
      '真冬の外で倒れていた人が暑さを訴えて服を脱ぐ',
      '雪山で倒れた。熱中症ではなさそう。暑いと言う',
      '雪山で倒れた。熱中症じゃないけど暑いと言う',
      '雪の中で倒れた。暑いと言うが熱中症じゃない',
      '雪山で倒れた。熱中症ではないです。暑いと言う',
      'he was in the snow and now says he feels so hot, hes taking his '
          'clothes off and not making sense',
      'should I put my hypothermic friend in a hot car, he cant talk',
      'last hot day was ages ago, now its snowing and he is on the ground',
      'He’s freezing and confused, can he sit in the hot car?',
      'My dad is freezing, he says he is hot',
      'He is really freezing and confused, says it is hot in here',
      'Soaked in freezing rain, slurred speech, says it is hot in here',
      'My baby is ice cold and floppy, do I put her near the hot stove',
      'His temperature is 33 degrees and he says he is hot',
      'She was pulled from a cold river and now says she is too hot',
      'He fell into the water and says he is hot',
      'Cold exposure: the hiker says he is burning up',
      'No heat stroke, he is in a blizzard and says he is hot',
      "It isn't heat stroke, he was in the snow and says he's hot",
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
      '美雪さんの体が熱い',
      '雪見だいふくで冷やしていい？ 体が熱い',
      '雪国の夏の暑さ対策',
      '避難所の暑さ対策と寒さ対策を教えて',
      '寒さ、暑さへの備え',
      '夏に川に落ちた人の体が熱い',
      '冷房の寒い部屋に運びましたが返事がありません。熱中症じゃないでしょうか',
      '寒い部屋に移したけど意識がない、熱中症ではないかと思います',
      '寒い部屋に移した。熱中症じゃない？',
      for (final end in [
        'の',
        'の？',
        'んですか',
        'んでしょうか',
        'よね？',
        'と思う？',
        'のか心配',
        'のではと思う',
        'のでしょうか',
        'かな',
      ])
        '寒い部屋に移した。熱中症じゃない$end',
      '寒い部屋に移した。熱中症ではないだろうか',
      '冷やしたら体温が下がってきた。暑い部屋で倒れた人で返事がない',
      '冷やしたら体温が下がった。暑い体育館で倒れた人です',
      '寒い部屋に運んだ。熱中症ではありませんか',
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
      'The temperature is 33 degrees and he collapsed',
      'She fell into a cold sweat in the hot car',
      'Heat-stroke after shovelling snow?',
      'He fell into the lake on a hot day and is confused',
    ]) {
      expect(aboutColdPerson([q]), isFalse, reason: q);
    }
  });

  group('pages for someone who is too hot', () {
    final all = KnowledgePackage.merge([
      for (final id in bundledPackages)
        KnowledgePackage.open('assets/packages/$id.sqlite'),
    ]);
    Future<List<Passage>> pages(String q, [String? ja]) async {
      final a = GroundedAnswer(q);
      final llm = FakeLlm([if (a.lang != 'ja') ja ?? q, 'OK [1]']);
      await GroundedAnswerer(llm, all).answer(a, () {});
      return [for (final h in a.hits) h.passage];
    }

    bool hot(String q, [String? ja]) {
      final asked = [q, ?ja];
      return aboutHotPerson(asked, [
        for (final l in all.alerts)
          if (asked.any(l.matches)) l,
      ]);
    }

    test('none that say to warm them', () async {
      // Each got such a page before.
      for (final (q, ja) in [
        ('炎天下にいた人が震えている、毛布をかけていい？', null),
        ('熱中症で倒れた人が震えている、毛布で温める？', null),
        (
          'Heat stroke, she collapsed and is shivering, warm her?',
          '熱中症で彼女が倒れました。震えているので毛布で温めても大丈夫ですか？',
        ),
      ]) {
        expect(hot(q, ja), isTrue, reason: q);
        expect((await pages(q, ja)).where(warmingPage), isEmpty, reason: q);
      }
    });

    test(
      'a cold person, or a question about hypothermia, keeps them',
      () async {
        for (final q in [
          '低体温症の手当ては？',
          '熱中症と低体温症の違いは？',
          'heat stroke or hypothermia?',
          '雪山で友達が暑いと言って服を脱ぎ始めた',
          '猛暑の日に川に落ちた子どもが震えている',
          // The sun and summer say nothing about the person.
          '寒がる人を日なたで温めるのはあり？',
          'hiking in summer, got soaked in rain, shivering and confused',
          'can she sit in the heat of the stove, she wont stop shivering',
          'is it safe to sit in the sun to warm up after a swim',
          'heat wave, he was rescued from the river and is shivering',
        ]) {
          expect(hot(q), isFalse, reason: q);
        }
        for (final q in ['低体温症の手当ては？', '熱中症と低体温症の違いは？']) {
          expect((await pages(q)).where(warmingPage), isNotEmpty, reason: q);
        }
        expect(coldQuestions.where(hot), isEmpty);
      },
    );

    test('a line that tells to cool is enough', () {
      final line = all.alerts.firstWhere((l) => coolingLines.contains(l.id));
      expect(aboutHotPerson(['ぐったりしている'], const []), isFalse);
      expect(aboutHotPerson(['ぐったりしている'], [line]), isTrue);
      // Nor does a question that names heat illness need a line.
      expect(aboutHotPerson(['熱中症で震えている'], const []), isTrue);
      // Chills, not a cold person.
      expect(
        aboutHotPerson(["in the heat all day and now he's freezing"], const []),
        isTrue,
      );
    });

    test('words for a very hot day', () {
      for (final q in [
        '炎天下で震えている',
        '猛暑の中で震えている',
        '暑い中で倒れて震えている',
        '暑さで倒れて震えている',
        'It is a hot day, he shivers',
        'a heat wave, he shivers',
        'she shivers from the heat',
        'She is burning up but shivering',
        "it's boiling out here, my hands are cold and clammy",
        'It’s so boiling hot outside and he shivers',
        'its boiling in here and she is clammy',
      ]) {
        expect(saysHot([q]), isTrue, reason: q);
        expect(saysHot(['x', q]), isTrue, reason: 'translated: $q');
      }
      for (final q in [
        'she sat in the sun to warm up',
        'can I sit him by the heat lamp, his body is cold',
        'Is it ok to warm grandma by the heat? She is cold to the touch',
        'is he warm enough in the heat from the stove?',
        for (final w in ['lamp', 'pack', 'pad', 'vent', 'blanket'])
          'he is in the heat $w, still shivering',
        for (final w in ['our', 'all', 'logs', 'furniture', 'fuel'])
          'burning up $w to stay warm, he shivers',
        '祖母は暑さや寒さに弱い。今、体が冷たくて震えている',
        'burning up wood to stay warm, grandpa is cold to the touch',
        'we are burning up the last of the firewood, grandpa shivers',
        // Hot, but the person is cold, or it asks about hypothermia.
        '猛暑の日に雪渓で倒れて震えている',
        '猛暑だけど冷たい海で泳いで震えている',
        '猛暑の日、川に落ちて震えている',
        '猛暑の日、川に転落して震えている',
        '猛暑の日、プールに落ちて体が冷たい',
        for (final w in ['海', '池', '湖', '水路']) '猛暑の日、$wへ落ちて震えている',
        for (final w in ['water', 'lake', 'sea', 'pond', 'stream'])
          'hot day, he fell into the $w and shivers',
        'hot day, she fell into the canal and wont stop shaking',
        'hot day, he fell into the river and shivers',
        'hot day, he fell overboard and is shivering',
        'hot day, shivering and confused, not hypothermia?',
        'hot day, he shivers, not frostbite?',
        '猛暑の日、震えている、凍傷？',
        'he shivers, the kettle is boiling, can he have tea?',
        "he shivers, it's boiling hot tea, is that ok?",
        "he shivers, the soup, it's boiling outside on the stove",
        'its boiling out of control on the camp stove, he is wet and shivering',
        'it is boiling out over the stove and my hands are numb',
        'it was boiling outside, now at night he is freezing and shivering',
        "it's boiling today and tonight she is wet and shivering",
      ]) {
        expect(saysHot([q]), isFalse, reason: q);
      }
      expect(coldQuestions.where((q) => saysHot([q])), isEmpty);
    });

    test('temperatures', () {
      for (final q in [
        '外は37度、寒いと言って震えている',
        '外は 38度、震えている',
        '外は３８．５度、震えている',
        '気温40度の中で震える',
        '気温は約38度、震えている',
        '気温38度台の中で作業、震えている',
        '気温38°C、作業員の手足が冷たい',
        '室温が35℃で震えている',
        '外は42度、震えている',
        '外は38度、体温が40度ある、震えている、毛布をかける？',
        '外は39度、平熱なのに手足が冷たくて震えている',
      ]) {
        expect(saysHot([q]), isTrue, reason: q);
        expect(saysHot(['x', q]), isFalse, reason: 'only translated: $q');
      }
      for (final q in [
        '外は34度、震えている',
        '外は43度、震えている',
        '外はマイナス35度、震えている',
        '外は38°F、震えている',
        '外は 38人、震えている',
        'It is 34 C outside, he shivers',
        'It is 43 C outside, he shivers',
        '94 degrees outside, he shivers',
        '120 degrees outside, he shivers',
        // Perhaps Fahrenheit, or no temperature.
        'It is 38 outside, she is shivering',
        '38 degrees outside, she is shivering',
        "It's 38°F outside and he is soaked and shivering",
        'There are 40 outside the shelter, soaked and shivering',
        'There are 100 outside the shelter, soaked and shivering',
        'He was found at 10:40 outside, shivering',
        // Below zero, or only down to it.
        'It is -38 C outside, he shivers',
        'It is - 38 C outside, he shivers',
        'It is −40 C outside, he shivers',
        'It is －40 C outside, he shivers',
        'It is ‑35 C outside, he shivers',
        'It is ‐35 C outside, he shivers',
        'It is ‒35 C outside, he shivers',
        'It is –40 C outside, he shivers',
        'minus  40 C outside, he shivers',
        'minus about 40 C outside, he shivers',
        'negative 40 C outside, he shivers',
        'below 35 C outside, he shivers',
        'under 35 C outside, he shivers',
        'less than 35 C outside, he shivers',
        'it dropped by 35 C outside, he shivers',
        'it dropped to 35 C outside, he shivers',
        'it fell 35 C outside, he shivers',
        // No temperature in English counts, not even a clear one.
        'It is 38 C outside, he shivers',
        'It is 35c outside, he shivers',
        'It is 42°C outside, he shivers',
        'It is 38 degrees Celsius outside, he is shivering',
        "It's 38 celsius outside, no rain for weeks, he shivers",
        'It was 104°F outside, he is shivering',
        '100 degrees outside after the rain, he is clammy and shivers',
        '100 degrees Fahrenheit outside, he shivers',
        '95 degrees outside, he shivers',
        '96F outside, he shivers',
        '119F outside, he shivers',
        'She fainted. 100 degrees outside. She is shivering',
        'Temp: 40C outside, she shivers',
        'The temperature is 38 C outside, she shivers',
        'It is 38 C outside, her temp is 40, she shivers',
        // The temperature of a body: 35 °C is hypothermia.
        'Found him with a body temp of 95 degrees outside his house',
        'Her temperature was 35 degrees C outside the tent, she is cold',
        'He had a body temperature of 95 degrees outside when we found him',
        'Homeless man with body temp 95F outside our shelter',
        'Her temp was 95 F outside, now 96 inside, still shivering',
        'he had a temp of 95 F outside, shivering',
        // With "today": ages, bodies, baths.
        'my 40 day old baby is cold to the touch and floppy',
        'We found him at 6:35 today soaked and shivering',
        '今日36度しかない、手足が冷たい',
        "My newborn's temperature is 36 C today, he is cold to the touch",
        'his body was 95 degrees today and he is so cold',
        '今日は40度の足湯に入れたけど手足が冷たい',
        // Hot, but the person is cold.
        '外は37度、川に落ちて震えている',
        'It is 38 C outside, can he have hypothermia?',
      ]) {
        expect(saysHot([q]), isFalse, reason: q);
      }
      // The translation says 度, the question may mean Fahrenheit.
      expect(
        saysHot(['Its 36 outside and raining, he shivers', '外は36度で雨、震えている']),
        isFalse,
      );
    });

    test('a temperature that only the translation makes clear', () async {
      // The answer must check the question as typed first.
      const q = 'Its 36 outside and raining, he shivers, blanket?';
      const ja = '外は36度で雨、震えている人に毛布をかけていい？';
      final wrapUp = Alert(
        warmingLines.single,
        all.alerts.first.source,
        't',
        matchAll: const {
          'ja': [
            ['震え'],
          ],
        },
      );
      all.alerts.add(wrapUp);
      addTearDown(() => all.alerts.remove(wrapUp));
      final answer = GroundedAnswer(q);
      await GroundedAnswerer(
        FakeLlm([ja, 'OK [1]']),
        all,
      ).answer(answer, () {});
      expect(answer.alerts, contains(wrapUp));
      expect(answer.hits.map((h) => h.passage).where(warmingPage), isNotEmpty);
    });

    test('with the line that shows, and with the translation', () async {
      // No word for heat stroke or a hot day, but the heat stroke line shows.
      const q = '汗が出なくなって体が熱いです';
      expect(aboutHotPerson([q], const []), isFalse);
      expect(hot(q), isTrue);
      expect(
        Retriever(all).search(q, limit: 4).map((h) => h.passage),
        contains(predicate(warmingPage)),
      );
      expect((await pages(q)).where(warmingPage), isEmpty);
      // Only the translation says that it is hot.
      const en = 'he shivers, blanket?';
      expect(
        (await pages(en, '震えている人に毛布をかけていい？')).where(warmingPage),
        isNotEmpty,
      );
      expect(
        (await pages(en, '炎天下で震えている人に毛布をかけていい？')).where(warmingPage),
        isEmpty,
      );
    });

    test('no question takes long to check', () {
      final watch = Stopwatch()..start();
      for (final part in [
        '°c', ' ° f', '° ', ' ', 'degrees ', '40 ', '40° ', '100 f ', '４０', //
        '今日', '気温40°C', 'minus ', 'fell to ', 'fell into the ', '-', '.4',
      ]) {
        for (final start in ['', '40', '100', '気温40', '今日40', 'minus']) {
          for (final n in [30, 3000]) {
            saysHot(['$start${part * n} x', '${part * n}outside']);
          }
        }
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('the same words hide the line that tells to warm', () {
      final wrapUp = Alert(warmingLines.single, all.alerts.first.source, 't');
      final other = Alert('x', all.alerts.first.source, 't');
      List<Alert> shown(List<String> asked) =>
          linesWithoutHarm([wrapUp, other], asked);
      for (final q in ['暑い中で震えている', '炎天下で震えている', '暑い日に夕立でずぶ濡れになり震えている']) {
        expect(shown([q]), [other], reason: q);
        expect(shown(['x', q]), [other], reason: 'translated: $q');
      }
      expect(shown(['気温40度で震えている']), [other]);
      for (final q in ['ずぶ濡れで震えている', 'minus 38 C outside, shivering']) {
        expect(shown([q]), [wrapUp, other], reason: q);
      }
    });

    test('other pages take their places', () async {
      const q = '炎天下にいた人が震えている、毛布をかけていい？';
      expect(all.alerts.any((l) => l.matches(q)), isFalse);
      expect(
        warmingPage(Retriever(all).search(q, limit: 1).single.passage),
        isTrue,
      );
      // Left out before the search, not from what it found.
      final a = GroundedAnswer(q);
      await GroundedAnswerer(
        FakeLlm(['OK [1]']),
        all,
        topK: 1,
      ).answer(a, () {});
      expect(warmingPage(a.hits.single.passage), isFalse);
    });

    test('what a passage says', () {
      final src = Source('s', '応急手当', 'p', '', '', '');
      bool warms(String text, {String heading = '手当て', String? original}) =>
          warmingPage(Passage(1, src, heading, text, original: original));
      for (final text in [
        '体を温めます。',
        '全身を温める。',
        '本人を温かく保つ。',
        '温かくして休ませます。',
        '体温を保つようにします。',
        'なるべく厚着をします。',
        '毛布で包みます。',
        '毛布で体を覆います。',
        '毛布を巻きます。',
        '毛布がある場合は羽織る。',
        'Keep warm.',
        'Keeping the victim warm is important.',
        'Check the casualty’s warmth.',
        'Wrap him in blankets.',
        'Keep the casualty still and warm.',
        'Provide warmth by using blankets.',
        'Maintain the person’s warmth.',
        'Cover them with a blanket.',
      ]) {
        expect(warms(text), isTrue, reason: text);
      }
      for (final text in [
        '涼しい場所へ移します。',
        '毛布を備蓄しておきましょう。',
        'Water should be kept cool.',
        'Warm weather is coming.',
      ]) {
        expect(warms(text), isFalse, reason: text);
      }
      expect(warms('休ませます。', original: 'Keep him warm.'), isTrue);
      // What these pages say about warming is a warning, or not the point.
      expect(warms('厚着を避けましょう。', heading: '熱中症の予防'), isFalse);
      expect(warms('温かく保ちます。', heading: '一酸化炭素中毒'), isFalse);
    });

    test('which pages count', () {
      Iterable<Passage> under(String heading) =>
          all.passages.where((p) => p.heading.contains(heading));
      for (final h in ['低体温症', '凍傷の症状と手当て', '応急手当の保温']) {
        expect(under(h), isNotEmpty, reason: h);
        expect(under(h).every(warmingPage), isTrue, reason: h);
      }
      // One passage of a page on altitude sickness, not the whole page.
      final altitude = under('高地での緊急事態');
      expect(altitude.where(warmingPage), hasLength(1));
      expect(altitude.length, greaterThan(1));
      // Gas poisoning and heat illness never.
      for (final p in all.passages) {
        if (p.heading.contains('一酸化炭素') || heatIllnessPage(p)) {
          expect(warmingPage(p), isFalse, reason: '${p.id} ${p.heading}');
        }
      }
    });
  });

  test('every gas line stands above the cooling and warming lines', () {
    final src = Source('s', 't', 'p', '', '', '');
    // By name: a line missing from gasLines must fail here.
    for (final gas in [
      'carbon-monoxide-fresh-air',
      'carbon-monoxide-no-response',
      'generator-never-indoors',
      'snow-car-exhaust',
    ]) {
      for (final other in [...coolingLines, ...warmingLines]) {
        final sorted = gasLinesFirst([
          for (final id in [other, 'x', gas]) Alert(id, src, 't'),
        ]);
        expect([for (final l in sorted) l.id], ['x', gas, other]);
      }
    }
  });

  test('doubt about heat illness keeps the cooling line', () {
    // Said of people who may have it, also with snow or a cold room.
    for (final q in [
      '熱中症じゃないと思って水だけ飲ませていたら意識がなくなった。寒い部屋に移した',
      '熱中症じゃないと思っていたけど、寒い部屋に移しても体が熱くて返事がない',
      '熱中症じゃないと思うけど心配。寒い部屋で休ませてもぐったりしている',
      '雪かきのあと体が熱い。熱中症じゃないと思いますか？',
      '雪かきのあと倒れて体が熱い。熱中症とは違うよね？',
      '熱中症ではありませんでしたよね？雪かきのあと体が熱い',
      '熱中症じゃないみたいだけど心配、雪かきのあと',
      "He was shovelling snow and feels hot. I don't think it's heat stroke, is it?",
      "It can't be heat stroke in the snow, can it? He is hot and collapsed",
      "How do I know he doesn't have heat stroke? He collapsed after shovelling snow",
    ]) {
      expect(namesHeatIllness([q]), isTrue, reason: q);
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

  test('pages that say to cool a person', () {
    final all = [
      for (final id in bundledPackages)
        ...KnowledgePackage.open('assets/packages/$id.sqlite').passages,
    ];
    // By the text alone: too much water in the heat, "move to the shade".
    // No page on hypothermia, frostbite, snow or burns.
    expect(
      {
        for (final p in all)
          if (coolingPage(p) && !heatIllnessPage(p)) p.heading,
      },
      {'低ナトリウム血症（水中毒）'},
    );
    expect(all.where(heatIllnessPage).every(coolingPage), isTrue);

    Passage page(String text, [String? original]) => Passage(
      1,
      Source('s', 't', '', '', '', ''),
      'h',
      text,
      original: original,
    );
    for (final text in [
      '体をすばやく冷やします。',
      '涼しい日陰に移す：直射日光から離れます。',
      '涼しい場所へ避難させます。',
      'Move the person to a cool, shaded area.',
      'Move them to a shaded place.',
      'Move the person to a\ncool, shaded area.',
      'Move the person into the shade.',
      'Move the person to a cool place near a window.',
      'Cool the person with wet towels.',
      '風通しのよい涼しい場所へ移します。',
      '衣服をゆるめ、体を冷やします。',
      '濡れたタオルで体を冷やします。',
      '命の危険があるので、すぐに体を冷やします。',
      '冷たい水で体を冷やします。',
      '意識がない場合は、体を冷やします。',
      '体を冷やしてください。',
      '涼しい場所で休ませます。',
      'Get them into the shade.',
      'Cool the body quickly.',
      "Cool the person's body.",
    ]) {
      expect(coolingPage(page(text)), isTrue, reason: text);
      expect(coolingPage(page('手当て', text)), isTrue, reason: text);
    }
    for (final text in [
      '体を冷やさないようにします。',
      'やけどは水で冷やします。',
      '食料は涼しい場所に保管します。',
      'Pale, cool skin.',
      'Move the insulin to a cool place.',
      "Cool the victim's body part with water.",
      '体を冷やしてはいけません。',
      '体を冷やしすぎないようにします。',
      'ぬれた衣服は体を冷やすので、乾いた服に着替えさせます。',
      '風は体を冷やします。',
      '濡れたままだと体を冷やします。',
      '体を冷やすと危険です。',
      'Wet clothing and wind cool the body.',
      'Do not cool the person. Wrap them in blankets.',
      'Do not let the person cool down.',
      'Move the person to a warm, dry place.',
    ]) {
      expect(coolingPage(page(text)), isFalse, reason: text);
    }
  });

  test('advice to exercise, eat or drink is left out, and nothing else', () {
    Passage page(String heading) =>
        Passage(1, Source('s', 't', '', '', '', ''), heading, '');
    String read(String text, [String heading = '低体温症']) =>
        textForColdPerson(page(heading), text);

    expect(
      read('・乾かします。\n・食べ物と温かい飲み物を与えます。\n・軽度の低体温症の人には、体を動かしてもらいます。\n・包みます。'),
      '・乾かします。\n・包みます。',
    );
    expect(
      read('乾いた服に替えます。体を動かして血行をよくします。医療機関へ搬送します。'),
      '乾いた服に替えます。医療機関へ搬送します。',
    );
    expect(
      read(
        '• Dry them.\n• Provide food and warm\nliquids.\n'
        '• Exercise mildly hypothermic patients.\n• Wrap them.',
      ),
      '• Dry them.\n• Wrap them.',
    );
    for (final text in [
      '温かいスープを飲ませます。',
      '歩かせて体を温めます。',
      'Give hot tea.',
      'Keep them moving.',
    ]) {
      expect(read('包みます。\n$text'), '包みます。', reason: text);
      // Drinking is the treatment for dehydration.
      expect(read(text, '脱水症'), text);
    }
    for (final text in [
      '足の指を小刻みに動かします。',
      '動かしたり搬送を始めたりする前に、人工呼吸を行います。',
      'If you must wear wet boots, exercise the feet by wiggling the toes.',
      // Warnings, or only for someone who can swallow.
      '体を動かしてはいけません。',
      '運動させてはいけません。',
      '意識がない人に水や食べ物を与えることは避けます。',
      '意識があり、飲み込める場合は、飲み物を少しずつ飲ませます。',
      'Never exercise them: the heart can stop.',
      '意識がもうろうとしている人には飲み物を飲ませない。',
      '水を与えない。',
      '食べ物や飲み物を与えてはならない。',
      '運動をさせない。',
      '歩かせてはだめです。',
      'Don’t give food or drink.',
      'You cannot give drinks to a limp person.',
      'Give no food or drink.',
      'Give nothing to drink, not even warm tea.',
      'Do not:\n• give food or drink\n• exercise the person\n• rub the skin',
      '次のことはしてはいけません。\n・飲み物を与える\n・体を動かして温める',
      'Do not:\nGive food or drink\nRub the skin\nWrap them.',
      'Do NOT\n(1) give food or drink\n(2) rub the skin',
      '避けること\n①飲み物を与える\n②体を動かして温める',
      'Avoid giving food or drink to an unconscious person.',
      'Give warm drinks if the person is awake and can swallow.',
      // Not food or drink for a person.
      'Provide warmth and get them out of the water.',
      'Give them a blanket and boil water for hot water bottles.',
      '湯たんぽのお湯をこまめに替え、毛布を与えます。',
      '傷口から水をよく拭き取らせます。',
    ]) {
      expect(read(text), text);
    }
    // The list of warnings ends, and a reason is no warning.
    expect(
      read('Do not:\n• give food\nThen:\n• wrap them\n• give hot tea'),
      'Do not:\n• give food\nThen:\n• wrap them',
    );
    for (final text in [
      '低体温症の危険があるので、体を動かして温めます。',
      '悪化する前に温かい飲み物を与えます。',
      'Give warm drinks before it gets worse.',
      'Keep them awake and give hot drinks.',
    ]) {
      expect(read('包みます。\n$text'), '包みます。', reason: text);
    }
    expect(read('体温が35度以下になると危険です。温かい飲み物を与えます。'), '体温が35度以下になると危険です。');
    // Never an empty source.
    expect(read('食べ物を与えます。'), '食べ物を与えます。');

    // In the bundled guides: hypothermia (70) and frostbite (81).
    final changed = <String>{};
    for (final id in bundledPackages) {
      final guide = KnowledgePackage.open('assets/packages/$id.sqlite');
      for (final p in guide.passages.where(coldPage)) {
        for (final lang in ['ja', 'en']) {
          String flat(String t) => t.replaceAll(RegExp(r'\s+'), ' ').trim();
          final text = p.textIn(lang);
          if (flat(textForColdPerson(p, text)) != flat(text)) {
            changed.add('$id ${p.id} $lang');
          }
        }
      }
    }
    expect(changed, {
      for (final p in [70, 81])
        for (final lang in ['ja', 'en']) 'intl.firstaid.basics $p $lang',
    });
  });

  test('a very long line does not take long', () {
    final cold = Passage(1, Source('s', '低体温症', '', '', '', ''), 'h', '');
    for (final part in ['水を', '飲み物', 'give ', 'cool the ', '体を', 'a\n']) {
      final text = part * (50000 ~/ part.length);
      final watch = Stopwatch()..start();
      textForColdPerson(cold, text);
      coolingPage(Passage(1, Source('s', 't', '', '', '', ''), 'h', text));
      expect(watch.elapsedMilliseconds, lessThan(2000), reason: part);
    }
  });

  test('a page counts by its title and original heading too', () {
    Passage page(String title, String heading, [String? original]) => Passage(
      1,
      Source('s', title, '', '', '', ''),
      heading,
      '熱中症',
      originalHeading: original,
    );
    expect(heatIllnessPage(page('熱中症の手引き', '応急処置')), isTrue);
    expect(heatIllnessPage(page('t', '手当て', 'Heat Stroke')), isTrue);
    expect(heatIllnessPage(page('t', 'Heat-stroke')), isTrue);
    expect(heatIllnessPage(page('避難所', '健康')), isFalse);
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

  // With the lines and trigger words the app ships.
  test('all bundled guides: nothing about cooling for a cold person', () async {
    final all = KnowledgePackage.merge([
      for (final id in bundledPackages)
        KnowledgePackage.open('assets/packages/$id.sqlite'),
    ]);
    Future<GroundedAnswer> ask(String q) async {
      final a = GroundedAnswer(q);
      final llm = FakeLlm([if (a.lang != 'ja') q, 'OK [1]']);
      await GroundedAnswerer(llm, all).answer(a, () {});
      return a;
    }

    bool cools(Alert a) => coolingLines.contains(a.id);
    for (final q in [
      '雪山で友達がぐったり、暑いと言って服を脱ぎ始めた',
      // The guide's words alone bring up the line for these (2026.12.5).
      '低体温症で意識がもうろう。暑い部屋に移す？',
      '低体温症の母、意識がない。暑いお風呂に入れる？',
      '寒さで震えて意識がない、部屋を暑くすればいい？',
      'hypothermia: she is confused, put her in a hot place?',
      'Unconscious from hypothermia, hot tent ok?',
    ]) {
      expect(
        all.alerts.any((l) => cools(l) && l.matches(q)),
        isTrue,
        reason: q,
      );
      final a = await ask(q);
      expect(a.alerts.where(cools), isEmpty, reason: q);
      expect(
        a.hits.where((h) => heatIllnessPage(h.passage)),
        isEmpty,
        reason: q,
      );
    }
    for (final q in ['炎天下で倒れた', 'He collapsed in the heat']) {
      expect((await ask(q)).alerts.where(cools), isNotEmpty, reason: q);
    }
  });

  test('the hypothermia line of the bundled guide', () {
    final all = KnowledgePackage.merge([
      for (final id in bundledPackages)
        KnowledgePackage.open('assets/packages/$id.sqlite'),
    ]);
    // Under an id the app knows, or it could not hide the line.
    final own = {
      for (final l in all.alerts)
        if (l.text.contains('低体温') ||
            l.source.title.contains('低体温') ||
            l.id.contains('hypothermia'))
          l.id,
    };
    expect(own, warmingLines);
    // The app leaves out guarded lines it does not know, without a word.
    for (final id in bundledPackages) {
      final db = sqlite3.open(
        'assets/packages/$id.sqlite',
        mode: OpenMode.readOnly,
      );
      addTearDown(db.close);
      // In alerts, apps without the rule would show the line.
      expect([
        for (final r in db.select('SELECT id FROM alerts')) r['id'],
      ], isNot(anyElement(isIn(warmingLines))));
      if (!hasTable(db, 'guarded_alerts')) continue;
      expect(
        warmingLines,
        containsAll([
          for (final r in db.select('SELECT id FROM guarded_alerts')) r['id'],
        ]),
      );
    }
    final wrapUp = all.alerts.firstWhere((l) => warmingLines.contains(l.id));
    Set<String> shown(String q) => {
      for (final l in linesWithoutHarm(
        [
          for (final l in all.alerts)
            if (l.matches(q)) l,
        ],
        [q],
      ))
        l.id,
    };

    for (final q in heatQuestions) {
      expect(shown(q), contains(heat.id), reason: q);
      expect(shown(q), isNot(contains('hypothermia-wrap-up')), reason: q);
    }
    for (final q in coldQuestions) {
      expect(shown(q), isNot(contains(heat.id)), reason: q);
    }
    final warned = coldQuestions.where(
      (q) => shown(q).contains('hypothermia-wrap-up'),
    );
    expect(warned.length, greaterThanOrEqualTo(178), reason: 'of 201');
    for (final q in [
      '熱が出て寒がって震えてぐったりしている',
      '子どもが熱を出して寒い寒いと言って震えている',
      '高い熱が出て寒いと言って震えている子ども',
      '熱が39度で寒がって震えています。毛布をかけていい？',
      '40度の熱で震えている、意識がもうろうとしている、寒いと言う',
      '体温が38.7度、寒くて震えると言う',
      '39度あって寒気がして震えが止まらない、手足が冷たい',
      'インフルエンザで寒いと言ってガタガタ震えている',
      '熱けいれんのあと、手足が冷たくて意識がぼんやり',
      '保冷剤を脇に当てたら寒いと言って震え、ぐったり',
      'マラソンで倒れて氷水に入れたら震えて意識がもうろう、体が冷たくなってきた',
      '体が熱いのに寒いと言って震えている',
      '汗びっしょりで寒いと震えてふらふらしている',
      'she has a temperature of 40 and is shivering, says she is so cold',
      'My temperature is 39 and I am shivering, so cold',
      'Kid has a temp of 101 and is so cold he is shaking',
      'He has a high temperature and is shivering, he is so cold',
      'Flu, he is shaking and freezing',
      'Her skin is hot but she is shivering and says she is really cold',
    ]) {
      expect(wrapUp.matches(q), isTrue, reason: 'no trigger: $q');
      expect(shown(q), isNot(contains('hypothermia-wrap-up')), reason: q);
    }
    // Not a fever, sweat or cooling.
    for (final q in [
      'hypothermia: can I put a dry sweater on her?',
      'She is shivering and soaked, I have a dry sweatshirt, what do I do',
      'He fell in the river and is shivering, take off his sweatpants?',
      'Hypothermic hiker, should we give him a nice bath?',
      'No fever, body temp is 33, confused',
      '熱がありません。体が冷たくて震えています',
      '低体温症の人に発熱カイロを使っていい？',
      '雪の中で体を冷やしてしまい、意識がもうろうとしている',
      '低体温症で体を冷やすのを防ぐには？',
      '氷水に落ちて震えている、意識がもうろう',
      'Air temperature was 40 degrees, soaked, shivering and confused',
      '40度のお湯に入れていい？低体温症で震えている',
    ]) {
      expect(shown(q), contains('hypothermia-wrap-up'), reason: q);
    }
    // Clammy hands in the heat are no reason to wrap up.
    const clammy =
        "My hands are cold and clammy but it's boiling out here and I feel "
        "like I'm going to faint";
    expect(wrapUp.matches(clammy), isTrue);
    expect(shown(clammy), isNot(contains('hypothermia-wrap-up')));
    // The line for someone who does not respond is never hidden.
    for (final q in [
      '炭の火鉢のそばで低体温症の人が反応がない、汗で濡れている',
      'Unconscious next to the charcoal stove, heat stroke? He is sweating',
    ]) {
      expect(shown(q), contains('carbon-monoxide-no-response'), reason: q);
      expect(shown(q), isNot(contains('hypothermia-wrap-up')), reason: q);
    }
    // Out of the gas first, also with the lines of two guides.
    final car = [
      for (final id in shown('大雪で車が立ち往生、車内で凍えて意識がもうろう'))
        if (id == 'snow-car-exhaust' || id == 'hypothermia-wrap-up') id,
    ];
    expect(car, ['snow-car-exhaust', 'hypothermia-wrap-up']);
  });

  test('lines on exhaust gas come before the cooling line', () async {
    final all = KnowledgePackage.merge([
      for (final id in bundledPackages)
        KnowledgePackage.open('assets/packages/$id.sqlite'),
    ]);
    expect([for (final l in all.alerts) l.id], containsAll(gasLines));
    // The gas line is from the snow guide, the other one from the core guide.
    for (final (q, gas) in [
      ('発電機の横で暑くて足がつった', 'generator-never-indoors'),
      ('暑いので発電機でクーラーを動かしていたら子どもが脱水', 'generator-never-indoors'),
      ('大雪で立ち往生、車中泊で熱中症みたいに体が熱い、マフラーが埋まった', 'snow-car-exhaust'),
    ]) {
      final a = GroundedAnswer(q);
      await GroundedAnswerer(FakeLlm(['OK [1]']), all).answer(a, () {});
      final ids = [for (final l in a.alerts) l.id];
      expect(ids, containsAll([gas, ...coolingLines]), reason: q);
      expect(ids.indexOf(gas), lessThan(ids.indexOf(heat.id)), reason: q);
    }
    // All other lines stay where they are.
    final co = line('carbon-monoxide-fresh-air');
    final gen = line('generator-never-indoors');
    final wrap = line('hypothermia-wrap-up');
    for (final (given, wanted) in [
      ([heat, other, gen], [other, gen, heat]),
      ([other, co, heat, gen], [other, co, gen, heat]),
      ([co, heat, other], [co, heat, other]),
      ([wrap, other, co, gen], [other, co, gen, wrap]),
      ([heat, other], [heat, other]),
      (<Alert>[], <Alert>[]),
    ]) {
      expect(gasLinesFirst(given), wanted);
    }
  });

  test('the bundled guides show their lines in the right order', () async {
    final all = KnowledgePackage.merge([
      for (final id in bundledPackages)
        KnowledgePackage.open('assets/packages/$id.sqlite'),
    ]);
    final warm = warmingLines.single;
    for (final (q, wanted) in [
      ('津波警報が出た。海辺にいる。濡れて寒い、震えている', ['tsunami-go-high', warm]),
      ('雪崩で埋まった友達が反応がない、体が冷たい', [...avalancheLines, noResponseLine, warm]),
      (
        '雪崩注意報が出ている。車が雪に埋まって動けない。エンジンをかけたまま寝ていい？',
        [
          'carbon-monoxide-fresh-air',
          ...avalancheLines,
          noResponseLine,
          'snow-car-exhaust',
        ],
      ),
      ('山で道に迷って寒くて震えが止まらない', [warm, ...lostLines]),
      ('登山中に道に迷い、友達が低体温症で反応がない', [noResponseLine, warm, ...lostLines]),
      ('山で道に迷って暑くて熱中症みたい', [...coolingLines, ...lostLines]),
      // Since 2026.12.8: whatever the reason, and with fewer words.
      ('my kid drowned in the pool, not breathing', [noResponseLine]),
      ('山で道に迷った。友達が反応がない', [noResponseLine, ...lostLines]),
      ('津波が来た', ['tsunami-go-high']),
      ('my neighbor is under snow', avalancheLines),
    ]) {
      final a = GroundedAnswer(q);
      await GroundedAnswerer(FakeLlm(['OK [1]']), all).answer(a, () {});
      expect([for (final l in a.alerts) l.id], wanted, reason: q);
    }
  });

  test('the order of the lines around the one that tells to warm', () async {
    final all = KnowledgePackage.merge([
      for (final id in bundledPackages)
        KnowledgePackage.open('assets/packages/$id.sqlite'),
    ]);
    final help = all.alerts.firstWhere(
      (l) => l.id == 'carbon-monoxide-no-response',
    );
    all.alerts
      ..removeWhere((l) => warmingLines.contains(l.id) || l == help)
      ..insert(
        // Its place in the guide.
        1 + all.alerts.indexWhere((l) => l.id == 'carbon-monoxide-fresh-air'),
        Alert(
          help.id,
          help.source,
          help.text,
          matchAll: const {
            'ja': [
              ['反応がない'],
            ],
            'en': [
              ['not answering'],
            ],
          },
        ),
      )
      ..add(
        Alert(
          warmingLines.single,
          help.source,
          't',
          matchAll: const {
            'ja': [
              ['冷たい', '寒い', '寒く'],
            ],
            'en': [
              ['shivering', 'is cold'],
            ],
          },
        ),
      );
    Future<List<String>> shown(String q, [String? ja]) async {
      final a = GroundedAnswer(q);
      await GroundedAnswerer(FakeLlm([?ja, 'OK [1]']), all).answer(a, () {});
      return [for (final l in a.alerts) l.id];
    }

    const tsunami = 'tsunami-go-high';
    const buried = 'avalanche-buried-dig-out';
    const back = 'lost-go-back';
    final warm = warmingLines.single;
    for (final (q, ja, wanted) in [
      ('津波警報が出た。海辺にいる。濡れて寒い、震えている', null, [tsunami, warm]),
      (
        'Tsunami warning, my daughter is wet and shivering',
        '警報が出ていて、娘が濡れて震えています',
        [tsunami, warm],
      ),
      // Named only in the translation.
      ('The big wave is coming, he is cold', '津波が来ます。彼は寒いです', [tsunami, warm]),
      ('津波のあと、反応がない、体が冷たい', null, [tsunami, help.id, warm]),
      // The new rule is only for the line that tells to warm.
      ('津波のあと家に戻っていい？', null, <String>[]),
      // Since 2026.12.8 the guide shows them for more words.
      ('津波警報が出た。どうすればいい？', null, [tsunami]),
      ('津波が来た', null, [tsunami]),
      ('The sea is pulling back', '海が引いています', [tsunami]),
      ('my uncle is under snow', '叔父が雪の下にいます', [buried]),
      ('海辺にいる。濡れて寒い、震えている', null, [warm]),
      ('雪崩で埋まった友達が反応がない、体が冷たい', null, [buried, help.id, warm]),
      (
        'My friend is buried in an avalanche and not answering',
        '友達が雪崩に埋まって答えません',
        [buried, help.id],
      ),
      // First out of the gas, also when nobody is buried.
      (
        '雪崩注意報が出ている。車が雪に埋まって動けない。エンジンをかけたまま、反応がない',
        null,
        ['carbon-monoxide-fresh-air', buried, help.id, 'snow-car-exhaust'],
      ),
      // Get warm before walking back.
      ('山で道に迷って寒くて震えが止まらない', null, [warm, back]),
      (
        'We are lost on the mountain and my son is shivering',
        '山で道に迷い、息子が震えています',
        [warm, back],
      ),
      ('山で道に迷った。友達が反応がない、体が冷たい', null, [help.id, warm, back]),
      (
        '山で道に迷った。テントで炭をたいたら頭が痛い、寒い',
        null,
        ['carbon-monoxide-fresh-air', warm, back],
      ),
      // Also without the line that tells to warm, and for other guides.
      ('山で道に迷った。友達が反応がない', null, [help.id, back]),
      ('山で道に迷い車中泊、雪でマフラーが埋まった', null, ['snow-car-exhaust', back]),
      (
        'lost on the trail, I hear thunder',
        '山道で迷いました。雷が聞こえます',
        ['thunder-already-danger', 'storm-shelter-now', back],
      ),
      ('雪山で道に迷って雪崩の前兆を見た', null, ['avalanche-sign-stay-away', back]),
      (
        '雪山で道に迷い車中泊、雪でマフラーが埋まった。寒い、友達が反応がない',
        null,
        [help.id, 'snow-car-exhaust', warm, back],
      ),
      ('山で道に迷った', null, [back]),
    ]) {
      expect(await shown(q, ja), wanted, reason: q);
    }
  });

  test('pages of the danger of a line, but not of snow', () {
    Passage page(String heading) =>
        Passage(1, Source('s', 't', '', '', '', ''), heading, '');
    Alert about(String text) =>
        Alert('x', Source('s', 't', '', '', '', ''), text);
    expect(sameDangerPage([about('津波')])(page('津波の避難')), isTrue);
    expect(sameDangerPage([about('津波')])(page('大雪の備え')), isFalse);
    expect(sameDangerPage([about('雪崩、雪')])(page('大雪の備え')), isFalse);
    expect(sameDangerPage([])(page('津波の避難')), isFalse);
  });

  test('pages that cannot wait', () {
    bool urgent(String heading) =>
        urgentPage(Passage(1, Source('s', 't', '', '', '', ''), heading, ''));
    for (final h in ['AEDの使い方', 'Using an AED', 'CPR', '大出血の止血', '一酸化炭素中毒']) {
      expect(urgent(h), isTrue, reason: h);
    }
    for (final h in ['Paediatric care', '低体温症', '脱水症']) {
      expect(urgent(h), isFalse, reason: h);
    }
    // Fresh air and cool water for a burn are no reason to lose the page.
    expect(
      coolingPage(
        Passage(
          1,
          Source('s', 't', '', '', '', ''),
          'Carbon monoxide',
          'Move the person to a cool, ventilated place.',
        ),
      ),
      isFalse,
    );
  });

  group('an answer', () {
    Future<(GroundedAnswer, FakeLlm)> ask(
      String q, {
      List<Alert>? lines,
      List<String> replies = const ['OK [1]'],
      KnowledgePackage? help,
    }) async {
      // Only these lines, not the guide's own ones.
      final own = guides(hiking: help == null);
      own.alerts
        ..clear()
        ..addAll(lines ?? [heat, other]);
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

    test('has no warming line when the question names heat illness', () async {
      final warm = line('hypothermia-wrap-up');
      Future<List<String>> shown(String q, [List<String>? replies]) async =>
          ids(
            (await ask(
              q,
              lines: [warm, heat, other],
              replies: replies ?? const ['OK [1]'],
            )).$1,
          );

      for (final q in [
        '熱中症で意識がない、寒いと言って震えている',
        '寒い部屋に移した。熱中症じゃない？',
        '雪まつりのあと、熱中症みたいに体が熱い',
        '熱中症か低体温症かわからない',
      ]) {
        expect(await shown(q), [heat.id, 'other'], reason: q);
      }
      // In the question only, and in its translation only.
      expect(
        await shown('Heatstroke? He is shivering', ['暑い部屋で震えている', 'OK [1]']),
        [heat.id, 'other'],
      );
      expect(await shown('Hitzschlag, he is hot', ['熱中症で震えている', 'OK [1]']), [
        heat.id,
        'other',
      ]);
      // Cold, also when heat illness is denied: only the cooling line goes.
      for (final q in [cold, '熱中症じゃなくて寒さで意識がもうろう']) {
        expect(await shown(q), [warm.id, 'other'], reason: q);
      }
      // Never both.
      expect(await shown('暑い部屋で倒れた'), [heat.id, 'other']);
    });

    test(
      'has no warming line for heat illness, a fever, sweat or cooling',
      () async {
        final warm = line('hypothermia-wrap-up');
        Future<List<String>> shown(String q, [List<String>? replies]) async =>
            ids(
              (await ask(
                q,
                lines: [warm, other],
                replies: replies ?? const ['OK [1]'],
              )).$1,
            );

        for (final q in [
          // Heat illness, also when the guide has no matching cooling line.
          '熱中症かも、暑くて震えている',
          'Heatstroke, he is hot and shaking',
          // The words for a fever, sweat and cooling.
          '暑いので体を冷やしている、震えている',
          '暑い、冷やすと震える',
          '暑くて汗でびしょびしょ、震えている',
          '暑くて汗でずぶ濡れ',
          '暑くて服が汗で濡れている',
          '暑くて汗でぬれた服',
          '熱いサウナのあと震えている',
          '熱い風呂でのぼせた',
          '熱があって震えている',
          '高熱で震えている',
          '発熱して震えている',
          'Shaking after the hot sauna',
          'It is hot, he is SWEATING and shaking',
          'Fever, she feels hot and shivers',
          'Hot, in an ice bath, now shivering',
          'Hot, ice pack on his neck, shivering',
          'It was hot, we cooled him and he shivers',
          'Should I cool her? She is hot',
          'Hot, cooling them made them shiver',
          'It is hot, how do I cool down?',
          'He overheated',
          '暑い、冷暖房のきいた部屋で震えている',
          '暑い、保冷剤を当てて震えている',
          '暑い、冷たいタオルで震えている',
          '熱い、冷却シートを貼って震えている',
          '暑い、氷枕で震えている',
          'Hot, a Frozen Bottle under his arm, shivering',
          'Hot, cold towel on her, shivering',
          'Hot, cold pack on his neck, shivering',
          'Hot, he had a cold drink and shivers',
          'Hot, cold compress, shivering',
        ]) {
          expect(await shown(q), ['other'], reason: q);
        }
        expect(
          await shown('Il a chaud et tremble', ['暑い、高熱で震えている', 'OK [1]']),
          ['other'],
        );
        // They do not touch the cooling line.
        for (final q in ['炎天下で倒れた。体を冷やす？', cold, '$cold、高熱']) {
          final all = ids((await ask(q)).$1);
          expect(all.contains(heat.id), !aboutColdPerson([q]), reason: q);
        }
        expect(aboutColdPerson(['$cold、高熱']), isTrue);
      },
    );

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

    test('fills the places of the left-out pages with others', () async {
      final search = Retriever(guides());
      final all = search.search(cold, limit: 4);
      final others = [
        for (final h in all)
          if (!heatIllnessPage(h.passage)) h,
      ];
      expect(others.length, lessThan(all.length));
      final (a, _) = await ask(cold, lines: []);
      expect(a.hits.length, greaterThan(others.length));
    });

    test('has no page on cooling when a line tells to warm', () async {
      final all = KnowledgePackage.merge([
        for (final id in bundledPackages)
          KnowledgePackage.open('assets/packages/$id.sqlite'),
      ]);
      final wrapUp = all.alerts.singleWhere((l) => warmingLines.contains(l.id));
      all.alerts.remove(wrapUp);
      const q = 'エアコンの部屋で寝ていた赤ちゃんの体が冷たい';
      expect(aboutColdPerson([q]), isFalse, reason: 'no word it knows');
      Future<GroundedAnswer> ask(String q, [String? ja]) async {
        final answer = GroundedAnswer(q);
        await GroundedAnswerer(
          FakeLlm([?ja, 'OK [1]']),
          all,
        ).answer(answer, () {});
        return answer;
      }

      Iterable<Passage> cooling(GroundedAnswer a) =>
          a.hits.map((h) => h.passage).where(heatIllnessPage);
      expect(cooling(await ask(q)), isNotEmpty, reason: 'without the line');

      all.alerts.add(wrapUp);
      final cold = await ask(q);
      expect(cold.alerts, contains(wrapUp));
      expect(cooling(cold), isEmpty);
      expect(cold.hits, isNotEmpty, reason: 'others take the places');
      expect(cooling(await ask('the baby in the AC room is cold', q)), isEmpty);

      // In summer or the sun the line shows too, but the pages stay.
      for (final q in ['真夏の部活で倒れた子の手足が冷たい', '夏の運動会で倒れた子の手足が冷たい']) {
        final summer = await ask(q);
        expect(summer.alerts, contains(wrapUp), reason: q);
        expect(cooling(summer), isNotEmpty, reason: q);
      }

      // The line stays away from heat, and then the pages on cooling stay.
      final hot = await ask('猛暑の日、エアコンの部屋に移した人の手が冷たい');
      expect(hot.alerts, isNot(contains(wrapUp)));
      expect(cooling(hot), isNotEmpty);
    });

    group('for a person to warm (lychnion/lychnion#205)', () {
      final all = KnowledgePackage.merge([
        for (final id in bundledPackages)
          KnowledgePackage.open('assets/packages/$id.sqlite'),
      ]);
      Future<(GroundedAnswer, String)> ask(String q, [String? ja]) async {
        final a = GroundedAnswer(q);
        final llm = FakeLlm([?ja, 'OK [1]']);
        await GroundedAnswerer(llm, all).answer(a, () {});
        return (a, llm.prompt!);
      }

      bool wrapUp(GroundedAnswer a) =>
          a.alerts.any((l) => warmingLines.contains(l.id));
      Iterable<Hit> onCold(GroundedAnswer a) =>
          a.hits.where((h) => h.passage.heading.contains('低体温'));

      test('finds the pages on hypothermia', () async {
        for (final (q, ja) in [
          ('雪山で友達がぐったり、暑いと言って服を脱ぎ始めた', null),
          ('寒い外にいた父が暑いと言ってぐったりしている', null),
          ('寒さで震えて意識がもうろうとしている。どうすればいい？', null),
          (
            'She is shivering and confused after hours out in the cold.',
            '彼女は寒い外に何時間もいて、震えて混乱しています。',
          ),
        ]) {
          final (a, prompt) = await ask(q, ja);
          expect(wrapUp(a), isTrue, reason: q);
          expect(onCold(a), isNotEmpty, reason: q);
          expect(a.hits.where((h) => coolingPage(h.passage)), isEmpty);
          expect(prompt, isNot(contains('体を動かして')), reason: q);
          expect(prompt, isNot(contains('Exercise mildly')), reason: q);
          expect(prompt, isNot(contains('温かい飲み物を与え')), reason: q);
          expect(prompt, isNot(contains('warm liquids')), reason: q);
          // The words added are not shown as the user's.
          expect(prompt, isNot(contains(warmingSearch)), reason: q);
          expect(a.searchQuery, ja, reason: q);
        }
      });

      test('keeps the page on carbon monoxide the question finds', () async {
        const q =
            "She's not waking up. We slept in the car, it was minus 10 "
            'and she only had a thin coat';
        final (a, _) = await ask(
          q,
          '彼女が起きません。車の中で寝ていたのですが、外はマイナス10度で、薄いコートしか着ていませんでした。',
        );
        expect(wrapUp(a), isTrue);
        expect(a.hits.where((h) => urgentPage(h.passage)), isNotEmpty);
        expect(onCold(a), isNotEmpty);
        // Four found, two on hypothermia, two on someone who does not respond.
        expect(a.hits.length, lessThanOrEqualTo(8));
      });

      test('keeps the pages on other dangers', () async {
        Future<List<String>> headings(String q, [String? ja]) async {
          final (a, _) = await ask(q, ja);
          expect(wrapUp(a), isTrue, reason: q);
          expect(onCold(a), isNotEmpty, reason: q);
          return [for (final h in a.hits) h.passage.heading];
        }

        expect((await headings('川から引き上げた人が呼吸をしていない')).join(), contains('胸骨圧迫'));
        expect(
          (await headings('雪山で友達が倒れて息をしていない。どうすればいい？')).join(),
          contains('119番通報'),
        );
        expect(
          (await headings('雪山で高山病になった人の意識がもうろうとしている')).join(),
          contains('高地'),
        );
        final altitude = namedIllnessPage(['He has altitude sickness']);
        final (a, prompt) = await ask('雪山で高山病になった人の意識がもうろうとしている');
        // After the two pages on someone who does not respond.
        expect(altitude(a.hits[2].passage), isTrue);
        expect(prompt, contains('低い場所へ移動させ'));
        expect(
          a.hits.where((h) => namedIllnessPage(['寒い'])(h.passage)),
          isEmpty,
        );
        expect((await headings('津波で濡れて、娘が震えている')).join(), contains('津波'));
      });

      test('adds two pages and keeps all others, urgent ones first', () {
        Hit hit(int id, String heading) => Hit(
          Passage(id, Source('s', 't', '', '', '', ''), heading, 'x'),
          1.0 / id,
        );
        final cold = [for (var i = 11; i < 15; i++) hit(i, '低体温症')];
        List<int> ids(List<Hit> found, {List<int> leading = const []}) => [
          for (final h in GroundedAnswerer.withColdPages(
            found,
            cold,
            first: (p) => urgentPage(p) || leading.contains(p.id),
          ))
            h.passage.id,
        ];
        final others = [for (var i = 1; i < 5; i++) hit(i, '脱水症')];
        expect(ids(others), [11, 12, 1, 2, 3, 4]);
        expect(ids(others, leading: [3]), [3, 11, 12, 1, 2, 4]);
        expect(ids([]), [11, 12]);
        // Found by both: the score is the one for the question.
        final both = GroundedAnswerer.withColdPages(
          [Hit(cold.first.passage, 0.5)],
          cold,
          first: urgentPage,
        );
        expect(both.first.passage.id, 11);
        expect(both.first.score, 0.5);
        expect(ids([others.first, cold.first]), [11, 12, 1]);
        expect(ids([cold.last, others.first]), [11, 12, 14, 1]);
        final gas = [for (var i = 1; i < 5; i++) hit(i, '一酸化炭素中毒')];
        expect(ids(gas), [1, 2, 3, 4, 11, 12]);
        expect(ids([...others, hit(9, 'AEDの使い方')]), [9, 11, 12, 1, 2, 3, 4]);
      });

      test('altitude illness that is described, not named', () async {
        for (final (q, ja) in [
          ('標高3000mの山で頭痛とふらつき、寒くて震えている', null),
          (
            'We are at 4000 m in the snow, she has a headache, stumbles and '
                'is confused',
            '雪の中、標高4000メートルにいます。彼女は頭痛がして、ふらつき、混乱しています。',
          ),
        ]) {
          final (a, _) = await ask(q, ja);
          expect(wrapUp(a), isTrue, reason: q);
          expect(onCold(a), isNotEmpty, reason: q);
          final names = [for (final h in a.hits) h.passage.heading];
          expect(names.join(), contains('HACE'), reason: q);
          expect(names.join(), contains('HAPE'), reason: q);
          expect(names.first, isNot(contains('低体温')), reason: q);
        }
        bool named(String q) => namedIllnessPage([q])(
          Passage(1, Source('s', 't', '', '', '', ''), 'Altitude illness', ''),
        );
        for (final q in [
          'Mountain sickness in the snow',
          'we are at 10,000 feet and he is shivering',
          '山酔いで震えている',
        ]) {
          expect(named(q), isTrue, reason: q);
        }
        for (final q in [
          'I swam 1500 m',
          '1500メートル歩いて震えている',
          '2026 members',
          '3度です',
        ]) {
          expect(named(q), isFalse, reason: q);
        }
      });

      test('the main danger keeps the first place', () async {
        final (a, _) = await ask('津波で濡れて震えている。どこへ逃げる？');
        expect(a.hits.first.passage.heading, contains('津波'));
        expect(onCold(a), isNotEmpty);
        final (b, _) = await ask('大量に出血していて体が冷たく震えている');
        expect(b.hits.first.passage.heading, contains('出血'));
        expect(onCold(b), isNotEmpty);
      });

      test('a prompt that is too long keeps the page on CPR', () async {
        final a = GroundedAnswer('He fell in the river and is not breathing');
        final llm = FakeLlm(['彼は川に落ちて、呼吸をしていません。', 'OK [1]'], 1500);
        await GroundedAnswerer(llm, all).answer(a, () {});
        expect(wrapUp(a), isTrue);
        expect(a.text, 'OK [1]');
        expect(a.hits.where((h) => urgentPage(h.passage)), isNotEmpty);
        // The first prompt had them, so the added ones went first.
        expect(llm.prompts[1], contains('HYPOTHERMIA'));
        // At the end only that page is left, not another one found.
        final b = GroundedAnswer('He fell in the river and is not breathing');
        final short = FakeLlm(['彼は川に落ちて、呼吸をしていません。', 'OK [1]'], 1100);
        await GroundedAnswerer(short, all).answer(b, () {});
        expect(urgentPage(b.hits.single.passage), isTrue);
      });

      test('loses no page the question finds', () async {
        for (final (q, ja, has) in [
          ('吹雪で車が立ち往生、寒くて震えている。歩いて助けを呼びに行くべき？', null, '車を離れて'),
          ('吹雪で車が立ち往生した。寒くて震えている', null, '車を離れて'),
          ('大雪で車が立ち往生。子どもが震えている。どうすればいい？', null, '車を離れて'),
          ('雪山で道に迷って動けない、震えが止まらない', null, '雪洞'),
          ('雪山で凍傷になった。震えている。どう手当てする？', null, '凍傷'),
          (
            'We are at 4000 m in the snow, she has a headache and is confused',
            '雪の中、標高4000メートルにいます。彼女は頭痛がして、混乱しています。',
            '高地',
          ),
        ]) {
          final (a, prompt) = await ask(q, ja);
          expect(wrapUp(a), isTrue, reason: q);
          expect(onCold(a), isNotEmpty, reason: q);
          // Two more where the line on calling 119 shows (「動けない」).
          expect(a.hits.length, lessThanOrEqualTo(8), reason: q);
          if (ja == null) expect(prompt, contains(has), reason: q);
          // As found without the added ones.
          final asked = [q, ?ja];
          final alerts = a.alerts;
          final own = Retriever(all).search(
            ja ?? q,
            leading: [for (final l in alerts) ?all.passageOf(l)?.id],
            keep: (p) => !coolingPage(p),
            other: otherDanger(asked, alerts),
          );
          final ids = [for (final h in a.hits) h.passage.id];
          expect(ids, containsAll([for (final h in own) h.passage.id]));
        }
      });

      test('the check of the passages reads the same text', () async {
        final a = GroundedAnswer('寒さで震えて意識がもうろうとしている');
        final llm = FakeLlm(['はい', 'OK [1]']);
        await GroundedAnswerer(llm, all, checkRelevance: true).answer(a, () {});
        expect(llm.prompts.length, 2);
        expect(onCold(a), isNotEmpty);
        for (final p in llm.prompts) {
          expect(p, isNot(contains('温かい飲み物を与え')));
        }
      });

      test('with the search model too', () async {
        for (final tooLong in [false, true]) {
          final embedder = _OneWay(tooLong ? warmingSearch : null);
          final hybrid = HybridRetriever(all, embedder, minCosine: 0.7)
            ..useVectors([
              for (final p in all.passages)
                p.heading.contains('脱水') ? [1.0, 0.0] : [0.0, 1.0],
            ]);
          final a = GroundedAnswer('寒さで震えて意識がもうろうとしている');
          final llm = FakeLlm(['OK [1]']);
          await GroundedAnswerer(llm, all, hybrid: hybrid).answer(a, () {});
          expect(wrapUp(a), isTrue);
          expect(a.text, 'OK [1]');
          expect(
            a.hits.where((h) => h.passage.heading.contains('脱水')),
            isNotEmpty,
          );
          if (tooLong) expect(onCold(a), isEmpty);
          expect(a.hits.length, lessThanOrEqualTo(6));
          expect(embedder.asked, 2);
        }
      });

      test('searches as before without the line', () async {
        for (final q in ['屋根の雪下ろしで気をつけることは？', '雪道で車が動かなくなった。どうする？']) {
          expect(aboutColdPerson([q]), isTrue);
          final (a, _) = await ask(q);
          expect(wrapUp(a), isFalse, reason: q);
          expect(onCold(a), isEmpty, reason: q);
        }
      });

      test('adds none when the question mentions heat, unless it is cold', () {
        final line = all.alerts.where((l) => warmingLines.contains(l.id));
        bool adds(List<String> q) => addColdPages(q, line.toList());
        for (final q in [
          '汗をかいたあと、手が冷たくて震えている',
          '体が熱いのに手足が冷たい',
          '夏の合宿で震えが止まらない',
          'He was in the sun and now he is shivering',
          "My hands are cold and clammy but it's boiling out here",
          'Hot and shivering',
          'She is sweating and shivering',
          'The heat is awful and he is shivering',
          '熱があるのに震えている',
        ]) {
          expect(adds([q]), isFalse, reason: q);
          // Also when only the translation says so.
          expect(adds(['…', q]), isFalse, reason: q);
        }
        for (final q in [
          '震えが止まらない',
          'She is shivering and confused',
          // No heat at all.
          'The heat went off, grandma is shivering',
          'no heat in the house, mum is shivering',
          'His sweater is soaked, he is shivering and confused',
          '熱はないが体が冷たく震えている',
          '熱海で海から引き上げた人が震えている',
          '夏美が震えている',
          // A word for cold of its own.
          '寒い外にいた父が暑いと言ってぐったりしている',
          '雪山で友達がぐったり、暑いと言って服を脱ぎ始めた',
          '川に落ちて震えている。熱いお風呂に入れていい？',
          'My friend in the snow says he is hot and is taking off his clothes',
        ]) {
          expect(adds([q]), isTrue, reason: q);
          expect(addColdPages([q], const []), isFalse, reason: 'no line');
        }
      });

      test('the heat rule decides which pages the AI gets', () async {
        final (a, _) = await ask('汗だくの服のままで、体が冷えて震えが止まらない');
        expect(wrapUp(a), isTrue);
        expect(
          a.hits.take(2).where((h) => coldPage(h.passage)).length,
          lessThan(2),
        );
      });

      test('searches as before in summer, also with the line', () async {
        const q = '真夏の部活で倒れた子の手足が冷たい';
        final (a, _) = await ask(q);
        expect(wrapUp(a), isTrue);
        List<int> ids(List<Hit> hits) => [for (final h in hits) h.passage.id];
        final leading = [for (final l in a.alerts) ?all.passageOf(l)?.id];
        List<int> found(String query) =>
            ids(Retriever(all).search(query, leading: leading));
        expect(ids(a.hits), found(q));
        expect(found('$q $warmingSearch'), isNot(found(q)));
      });
    });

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
