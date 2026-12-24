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

/// Places with an animal in their name: 「熊本で地震」 is not about bears.
final _places = RegExp('熊本|熊野|熊谷');

bool _mentions(String named, (List<String>, List<String>) terms) {
  final text = named.replaceAll(_places, '');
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

/// Which passages may answer: only those about an animal the question
/// names. A question about no animal keeps every passage. When none is
/// left, the app answers "no answer in the sources" instead of letting the
/// model borrow advice for another animal.
///
/// With [orNone], passages that name no animal may answer too.
bool Function(Passage) sameAnimal(
  List<String> questionTexts, {
  bool orNone = false,
}) {
  final asked = {for (final q in questionTexts) ...animalsIn(q)};
  return (p) {
    if (asked.isEmpty) return true;
    final about = animalsIn('${p.source.title} ${p.heading} ${p.text}');
    return about.isEmpty ? orNone : about.intersection(asked).isNotEmpty;
  };
}

/// Hazards whose advice must not be mixed: thunder in the mountains got the
/// volcano page's "go down or hide behind rocks". The words cannot cover
/// all a person may say ("the sea is pulling back"), so they only decide
/// the order of the pages ([otherDanger], [arrange]), never what is found.
final _hazards = <String, (List<String> ja, RegExp en)>{
  'eruption': (
    ['噴火', '火山', '噴石', '噴煙', '降灰', '灰', '軽石', '火砕流', '溶岩', '火口'],
    RegExp(
      r'\b(erupt|volcan|lava|magma|crater|pumice|pyroclastic|ash(es|y|fall)?\b)',
    ),
  ),
  'earthquake': (
    ['地震', 'じしん', '余震', '震度', '揺れ', '地面が動', '家具が倒'],
    RegExp(
      r'\b(earthquake|quake|aftershock|shak(e|es|en|ing)\b|shook\b|tremor)',
    ),
  ),
  'tsunami': (
    ['津波', 'つなみ', '潮が引', '潮が急', '海が引', '引き波'],
    RegExp(
      r'\b(tsunami|tidal wave|'
      r'(sea|water|tide|ocean)\b.{0,30}\b(pull|draw|reced|retreat))',
    ),
  ),
  'lightning': (['雷', '積乱雲'], RegExp(r'\b(thunder|lightning|cumulonimbus)')),
  'snow': (
    ['雪', 'なだれ'],
    RegExp(
      r'\b(snow(y|ed|ing|fall|storm|field|drift|pack)?s?\b|avalanche|blizzard)',
    ),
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

/// A sting or bite without a word about what did it: any of these.
final _stingOrBite = RegExp(
  r'刺され|さされ|刺した|噛|咬|かまれ|\b(stung|stings?|(?<!\ba )bit|bites?|bitten)\b',
  caseSensitive: false,
);
const _stingOrBiteAnimals = {'bee', 'tick', 'snake', 'jellyfish'};

/// Which passages are from a source about another hazard or animal (by its
/// title) than the ones the question or its safety [lines] name. None
/// without a line or when nothing is named: then the danger is not known.
/// Sources whose title names no danger (preparing, first aid, hiking) are
/// never about another one.
bool Function(Passage) otherDanger(
  List<String> questionTexts,
  List<Alert> lines,
) {
  Set<String> dangersIn(String text) => {
    ...hazardsIn(text),
    ...animalsIn(text),
  };
  final asked = {
    if (lines.isNotEmpty)
      for (final q in questionTexts) ...{
        ...dangersIn(q),
        if (_stingOrBite.hasMatch(q)) ..._stingOrBiteAnimals,
      },
    for (final l in lines) ...dangersIn('${l.source.title} ${l.text}'),
  };
  return (p) {
    final about = dangersIn(p.source.title);
    return asked.isNotEmpty &&
        about.isNotEmpty &&
        about.intersection(asked).isEmpty;
  };
}
