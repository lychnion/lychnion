import 'knowledge_package.dart';

/// Lines that tell the reader to cool a person (jp.bousai.core). For
/// someone with hypothermia that is harmful, and words that must be there
/// cannot tell the two apart: people with severe hypothermia may say they
/// are hot and undress (「雪山で友達が暑いと言って服を脱ぎ始めた」). So
/// these lines need words that must *not* be there as well.
const coolingLines = {'heatstroke-call-ambulance'};

/// Words that say it is cold around the person, or that the person is.
/// Kept narrow, since a hit hides a safety line. Left out on purpose:
///
/// - 震え, "shivering", 「寒いと言う」, 寒気: also seen with heat stroke.
/// - 冷たい, 氷, "cold", "ice", "frozen", "freezing water": said of what
///   is used to cool a person.
final _cold = RegExp(
  '雪|低体温|凍え|こごえ|凍死|凍傷|'
  '寒さ|寒い(中|外|部屋|家|所|場所|避難所|車|日|夜|朝|冬|山)|'
  r'\b(snow(y|ed|ing|fall|storm|field|drift)?|blizzard|avalanche|'
  r'hypotherm\w*|frostbit\w*|'
  r"(is|are|am|was|were|he's|she's|it's|they're|i'm|hes|shes) freezing"
  r'(?! (cold )?(water|pack|towel|drink)))\b',
  caseSensitive: false,
);

/// The question names heat illness itself: the line stays, whatever else
/// is said ("heat stroke or hypothermia?"), but not for 「熱中症じゃなくて」.
final _heatIllness = RegExp(
  '熱中症(?!じゃな|ではな|でな)|熱射病|日射病|熱疲労|'
  r'heat ?stroke|heat exhaustion|heat illness|sun ?stroke',
  caseSensitive: false,
);

/// Those of [lines] that must not be shown for this question: advice to
/// cool a person when the question says it is cold. [questionTexts] is the
/// question and, if there is one, its translation.
List<Alert> wrongForCold(List<Alert> lines, List<String> questionTexts) {
  final texts = [for (final t in questionTexts) t.replaceAll('’', "'")];
  if (!texts.any(_cold.hasMatch) || texts.any(_heatIllness.hasMatch)) {
    return const [];
  }
  return [
    for (final l in lines)
      if (coolingLines.contains(l.id)) l,
  ];
}
