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
/// volcano page's "go down or hide behind rocks". People also describe a
/// hazard without naming it ("ash and rocks are falling"), and leaving out
/// its page would then be dangerous: rather a word too many here. English
/// words count from their start ("ash" is not in "flash").
final _hazards = <String, (List<String> ja, RegExp en)>{
  'eruption': (
    ['噴火', '火山', '噴石', '噴煙', '降灰', '灰が', '火砕流', '溶岩', '火口'],
    RegExp(r'\b(erupt|volcan|lava|magma|crater|pyroclastic|ash(es)?\b)'),
  ),
  'earthquake': (
    ['地震', '余震', '震度', '揺れ'],
    RegExp(r'\b(earthquake|quake|aftershock|shak(e|es|ing)\b|tremor)'),
  ),
  'tsunami': (['津波'], RegExp(r'\b(tsunami|tidal wave)')),
  'lightning': (['雷', '積乱雲'], RegExp(r'\b(thunder|lightning|cumulonimbus)')),
  'snow': (
    ['雪'],
    RegExp(r'\b(snow(y|ing|fall|storm|field)?s?\b|avalanche|blizzard)'),
  ),
};

/// The hazards a text names.
Set<String> hazardsIn(String text) {
  final lower = text.toLowerCase();
  return {
    for (final MapEntry(:key, value: (ja, en)) in _hazards.entries)
      if (ja.any(text.contains) || en.hasMatch(lower)) key,
  };
}

/// Which passages may answer a question with safety [lines]: not those of a
/// source about another hazard or animal (by its title) than the ones the
/// question or its lines name. Sources whose title names none (preparing,
/// first aid, hiking) stay. Null, every passage, without a line or when
/// nothing is named: then the danger is not known.
bool Function(Passage)? sameHazard(
  List<String> questionTexts,
  List<Alert> lines,
) {
  if (lines.isEmpty) return null;
  Set<String> dangersIn(String text) => {
    ...hazardsIn(text),
    ...animalsIn(text),
  };
  final asked = {
    for (final q in questionTexts) ...dangersIn(q),
    for (final l in lines) ...dangersIn('${l.source.title} ${l.text}'),
  };
  if (asked.isEmpty) return null;
  return (p) {
    final about = dangersIn(p.source.title);
    return about.isEmpty || about.intersection(asked).isNotEmpty;
  };
}
