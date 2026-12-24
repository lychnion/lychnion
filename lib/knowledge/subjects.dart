import 'knowledge_package.dart';
import 'retriever.dart';

/// Animals whose advice must never be swapped: tick advice is wrong for a
/// snake bite, bear advice wrong for a boar. Found in the test questions:
/// "How do I treat a snake bite?" got the 林野庁 tick page (it shares 咬 with
/// ダニ刺咬) and the model rewrote it as snake advice.
// Hiragana only where it cannot hide in ordinary words (いまだに, くまなく).
const _animals = <String, (List<String> ja, List<String> en)>{
  'snake': (
    ['ヘビ', '蛇', 'へび', 'マムシ', 'まむし', 'ハブ', 'ヤマカガシ'],
    ['snake', 'snakebite', 'viper', 'adder'],
  ),
  'tick': (['ダニ'], ['tick']),
  'bee': (['ハチ', '蜂'], ['bee', 'wasp', 'hornet']),
  'bear': (['クマ', '熊'], ['bear']),
  'boar': (['イノシシ', '猪'], ['boar']),
  'jellyfish': (['クラゲ', 'くらげ'], ['jellyfish']),
};

bool _mentions(String text, (List<String>, List<String>) terms) {
  final lower = text.toLowerCase();
  return terms.$1.any(text.contains) ||
      terms.$2.any(
        (w) => RegExp('\\b${RegExp.escape(w)}s?\\b').hasMatch(lower),
      );
}

/// The animals a text talks about.
Set<String> animalsIn(String text) => {
  for (final e in _animals.entries)
    if (_mentions(text, e.value)) e.key,
};

/// Keeps only passages about an animal the question names. A question
/// about no animal keeps every passage. When none is left, the app answers
/// "no answer in the sources" instead of letting the model borrow advice
/// for another animal.
List<H> sameAnimal<H extends Hit>(List<String> questionTexts, List<H> hits) {
  final asked = {for (final q in questionTexts) ...animalsIn(q)};
  if (asked.isEmpty) return hits;
  return [
    for (final h in hits)
      if (animalsIn(
        '${h.passage.source.title} ${h.passage.heading} ${h.passage.text}',
      ).intersection(asked).isNotEmpty)
        h,
  ];
}

/// Hazards whose advice must not be mixed: thunder in the mountains got the
/// volcano page's "go down or hide behind rocks".
const _hazards = <String, List<String>>{
  'eruption': ['噴火', '火山', 'erupt', 'volcan'],
  'earthquake': ['地震', '揺れ', 'quake', 'shaking', 'tremor'],
  'tsunami': ['津波', 'tsunami'],
  'lightning': ['雷', '積乱雲', 'thunder', 'lightning', 'cumulonimbus'],
  'snow': ['雪', 'snow', 'avalanche', 'blizzard'],
};

/// The hazards a text names.
Set<String> hazardsIn(String text) {
  final lower = text.toLowerCase();
  return {
    for (final e in _hazards.entries)
      if (e.value.any(lower.contains)) e.key,
  };
}

/// Leaves out sources about another hazard (by their title) than the ones
/// the question or its safety [lines] name. Sources whose title names no
/// hazard (preparing, first aid, hiking) stay. Only with a safety line:
/// then the question is known to be about that danger.
List<H> sameHazard<H extends Hit>(
  List<String> questionTexts,
  List<Alert> lines,
  List<H> hits,
) {
  if (lines.isEmpty) return hits;
  final asked = {
    for (final q in questionTexts) ...hazardsIn(q),
    for (final l in lines) ...hazardsIn('${l.source.title} ${l.text}'),
  };
  if (asked.isEmpty) return hits;
  return [
    for (final h in hits)
      if (hazardsIn(h.passage.source.title) case final about
          when about.isEmpty || about.intersection(asked).isNotEmpty)
        h,
  ];
}
