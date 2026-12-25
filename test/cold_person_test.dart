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
  bool hidden(List<String> texts) => wrongForCold([heat], texts).isNotEmpty;

  test('hidden when the question says it is cold', () {
    for (final q in [
      '雪山で友達がぐったり、暑いと言って服を脱ぎ始めた',
      '雪の中にいた人が暑いと言って服を脱ぎ始めた 様子がおかしい',
      '寒い外にいた父が暑がって服を脱いでる ろれつが回らない',
      '凍えてる人を暑い車に入れたらぐったりした',
      '低体温症で震えが止まらない、部屋を暑くしてもいい？ 意識がもうろう',
      '熱中症じゃなくて寒さで意識がもうろうとしてる',
      'he was in the snow and now says he feels so hot, hes taking his '
          'clothes off and not making sense',
      'should I put my hypothermic friend in a hot car, he cant talk',
      'last hot day was ages ago, now its snowing and he is on the ground',
      'He’s freezing and confused, can he sit in the hot car?',
      'Blizzard. She says she is hot and will not wake up',
    ]) {
      expect(hidden([q]), isTrue, reason: q);
    }
  });

  test('stays for heat, also with cold things and shivering', () {
    for (final q in [
      '炎天下で倒れた。冷たい水や氷で冷やしていい？',
      '真夏の車内に閉じ込められた子供がぐったり',
      '暑い体育館で倒れて、寒気がすると言って震えている',
      '暑さで倒れた人が寒いと言っている',
      '雪まつりのあと、熱中症みたいに体が熱い',
      '熱中症か低体温症かわからない',
      'collapsed in the heat, can I use frozen bottles or ice?',
      'She passed out on a hot day and is shivering',
      'Hot day, he fainted. It is freezing cold water, can I pour it on him?',
      'heatstroke or hypothermia? he is wet and passed out',
      'Sun stroke in the snow, what do I do?',
    ]) {
      expect(hidden([q]), isFalse, reason: q);
    }
  });

  test('the translation counts as well as the question', () {
    expect(hidden(['Er lag im Schnee', '雪の中にいて暑いと言う']), isTrue);
    expect(hidden(['Hitzschlag im Schnee', '雪の中で熱中症']), isFalse);
  });

  test('only lines that tell to cool a person', () {
    expect(wrongForCold([other, heat], ['雪の中で暑い']), [heat]);
    expect(wrongForCold([other], ['雪の中で暑い']), isEmpty);
  });

  test("the heat stroke line of the bundled guides keeps its id", () {
    for (final a in guides().alerts) {
      if (a.text.contains('熱中症') || a.source.title.contains('熱中症')) {
        expect(coolingLines, contains(a.id));
      }
    }
  });

  group('an answer', () {
    Future<GroundedAnswer> ask(String q, [List<Alert>? lines]) async {
      final own = guides()..alerts.addAll(lines ?? [heat, other]);
      final a = GroundedAnswer(q);
      await GroundedAnswerer(FakeLlm(['OK [1]']), own).answer(a, () {});
      return a;
    }

    test('has the other lines, not this one', () async {
      final a = await ask('雪の中にいた人が低体温症で、暑いと言っている');
      expect(a.alerts.map((l) => l.id), ['other']);
      expect(a.hits, isNotEmpty);
    });

    test('leaves out the pages a hidden line comes from', () async {
      const q = '雪の中にいた人が低体温症で、暑いと言っている';
      Set<String> from(GroundedAnswer a) => {
        for (final h in a.hits) h.passage.source.id,
      };
      const page = 'army-tc-21-3';
      expect(from(await ask(q)), contains(page));
      final source = guides().passages
          .firstWhere((p) => p.source.id == page)
          .source;
      final line = Alert(heat.id, source, '体を冷やす', matchAll: heat.matchAll);
      expect(from(await ask(q, [line])), isNot(contains(page)));
    });

    test('has the line for heat', () async {
      final a = await ask('炎天下で倒れた');
      expect(a.alerts, contains(heat));
    });
  });
}
