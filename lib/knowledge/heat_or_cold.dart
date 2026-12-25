import 'knowledge_package.dart' show Alert;

/// The line for a person with heat illness: call an ambulance, cool the body.
const heatLineId = 'heatstroke-call-ambulance';

/// The line for a person with hypothermia: keep them wrapped up and dry.
/// Not in a released guide yet. The app has to know it first, because an
/// app without this rule would show it to heat patients too.
const coldLineId = 'hypothermia-wrap-up';

/// The safety lines among [lines] that match one of [texts]: the question
/// and, when it was translated for the search, its translation.
List<Alert> matchingLines(List<Alert> lines, List<String> texts) => [
  for (final line in lines)
    if (texts.any(line.matches)) line,
];

/// [matched] without the safety line that could harm: cooling a person with
/// hypothermia, or wrapping up a person with heat illness. The trigger words
/// in a guide cannot tell the two apart ("Unconscious from hypothermia, hot
/// tent ok?" has a word for heat), and older guides keep their words.
///
/// A question that names heat illness is about heat, also with a cold word
/// in it ("heatstroke, should I use icy water?"). Any other question with a
/// cold word is about cold. All other lines stay.
List<Alert> withoutOppositeLine(List<Alert> matched, List<String> texts) {
  final hidden = _hasAny(texts, namesHeatIllness)
      ? coldLineId
      : _hasAny(texts, coldWords)
      ? heatLineId
      : null;
  return [
    for (final line in matched)
      if (line.id != hidden) line,
  ];
}

/// Parts of words, as in [Alert.matches].
bool _hasAny(List<String> texts, List<String> words) => texts.any((text) {
  final lower = text.toLowerCase();
  return words.any((w) => text.contains(w) || lower.contains(w));
});

// Changing a word can hide advice a person needs: both lists need the same
// approval as the safety lines. A space at the end of a word is meant.

const namesHeatIllness = [
  '熱中症',
  '熱射病',
  '日射病',
  '熱疲労',
  'ねっちゅうしょう',
  'heatstroke',
  'heat strok',
  'heat exhaustion',
  'heat illness',
  'sunstroke',
  'hyperthermi',
  'from the heat',
  'fainted from heat',
  'collapsed from heat',
  'in the heat ',
  'in the heat.',
  'in the heat,',
  'in the heat?',
  'in the heat!',
];

const coldWords = [
  '低体温',
  '寒く',
  '寒い',
  '寒さ',
  '寒す',
  '寒か',
  '寒が',
  '極寒',
  '凍え',
  '凍死',
  '凍りつ',
  '雪',
  '冷え切',
  '冷えき',
  '冷えて',
  '冷えた',
  '冷たくなって',
  '体が冷た',
  '体は冷た',
  '氷点下',
  '真冬',
  '冬の',
  '海に落',
  '川に落',
  '湖に落',
  'hypotherm',
  'hypotermi',
  'freezing',
  'frozen',
  'frostbit',
  'snow',
  'icy water',
  'ice cold and',
  'is ice cold',
  'so cold',
  'feels cold',
  'is very cold',
  'is really cold',
  'from the cold',
  'in the cold.',
  'in the cold,',
  'in the cold?',
  'blizzard',
  'fell in river',
  'fell in lake',
  'fell in sea',
  'fell in icy',
  'fell in cold water',
  'fell into river',
  'fell into lake',
  'fell into sea',
  'fell into icy',
  'fell into cold water',
  'fell in the river',
  'fell in the lake',
  'fell in the sea',
  'fell in the icy',
  'fell in the cold water',
  'fell into the river',
  'fell into the lake',
  'fell into the sea',
  'fell into the icy',
  'fell into the cold water',
  'fell in a river',
  'fell in a lake',
  'fell in a sea',
  'fell in a icy',
  'fell in a cold water',
  'fell into a river',
  'fell into a lake',
  'fell into a sea',
  'fell into a icy',
  'fell into a cold water',
  'cold and confus',
  'cold and shiv',
  'cold and wet',
  "cold and won't",
  'cold and won’t',
  'cold and wont',
  'cold and not ',
  'cold and unres',
  'cold and uncon',
  'cold and floppy',
  'cold and dizzy',
  'cold and drows',
  'cold and sleepy',
  'cold and weak',
  'cold and stiff',
  '震えが止ま',
  '震えてい',
  '震えて意識',
  'stop shivering',
  'shivering and',
  'he is cold',
  "he's cold",
  'hes cold',
  'baby is cold',
  'body is cold',
];
