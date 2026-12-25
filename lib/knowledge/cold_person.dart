import 'knowledge_package.dart';

/// Lines that tell the reader to cool a person (jp.bousai.core). For
/// someone with hypothermia that is harmful, and the words that bring up a
/// line cannot tell the two apart: people with severe hypothermia may say
/// they are hot and undress (「雪山で友達が暑いと言って服を脱ぎ始めた」).
/// So [aboutColdPerson] looks for words that must *not* be there.
const coolingLines = {'heatstroke-call-ambulance'};

/// Lines that tell the reader to keep a person warm: harmful for someone
/// with heat illness. Not in a released guide yet. The app has to know the
/// id first, because an app without this check would show the line.
const warmingLines = {'hypothermia-wrap-up'};

/// Lines on exhaust gas and carbon monoxide (jp.bousai.core, jp.bousai.snow).
const gasLines = {
  'carbon-monoxide-fresh-air',
  'carbon-monoxide-no-response',
  'generator-never-indoors',
  'snow-car-exhaust',
};

/// [lines] with the [coolingLines] and [warmingLines] below the last of the
/// [gasLines]: first out of the gas, and a screen reader reads only the first
/// line. A guide stores its own lines in this order, but the lines of two
/// guides follow each other.
List<Alert> gasLinesFirst(List<Alert> lines) {
  final last = lines.lastIndexWhere((l) => gasLines.contains(l.id));
  bool early(int i) =>
      i < last &&
      (coolingLines.contains(lines[i].id) ||
          warmingLines.contains(lines[i].id));
  return [
    for (var i = 0; i <= last; i++)
      if (!early(i)) lines[i],
    for (var i = 0; i < last; i++)
      if (early(i)) lines[i],
    ...lines.skip(last + 1),
  ];
}

/// It is cold around the person, or the person is, whatever else is said.
///
/// Kept narrow, since a hit hides a safety line. Left out on purpose:
///
/// - 震え, "shivering", 「寒いと言う」, 寒気: also seen with heat stroke.
/// - 冷たい, 氷, "cold", "ice", "frozen": said of what cools a person.
final _cold = RegExp(
  // Not the names 雪子 and 美雪, the ice cream 雪見だいふく, nor 雪国 (also
  // hot in summer).
  '(?<!美)雪(?![子見国])|低体温|凍死|凍傷|体温[がはも]?(低|3[0-4]|３[０-４])|'
  r'\b(snow(y|ed|ing|fall|storm|field|drift)?|blizzard|avalanche|'
  r'(?<!\bnot )hypotherm\w*|frostbit\w*|'
  r'body temp(erature)? is (very |too |so )?low|'
  // Not "the temperature is 33": that is a hot day.
  r'(his|her|my|their|body) temp(erature)? (is |was |of )?(only )?3[0-4]|'
  r'(fell|fallen|falls) (in|into|through) (the |a |an )?'
  r'(ice|(icy|ice cold|freezing|freezing cold|cold) '
  r'(water|river|lake|sea|pond)))\b',
  caseSensitive: false,
);

/// Also cold, but said with heat stroke too: of chills (「凍えるように震え
/// ている」, "he's freezing"), of where to cool the person (寒い部屋), or of
/// a fall into water in summer.
/// Counts only when [_hotAround] finds nothing.
final _maybeCold = RegExp(
  '凍え|こごえ|凍りそう|冷え切|冷えき|真冬|冷たい(海|川)|(川|海|池|湖)に落ち|体温が下がって[^。]{0,8}暑|寒いのに[^。]{0,12}暑|'
  '(?<!暑さ|暑さ[とやも])寒さ(?![とやも]?暑さ)|'
  '寒い(中|外|部屋|家|所|場所|避難所|車|日|夜|朝|冬|山)|'
  r'\b(out in the cold|cold exposure|freezing (temperatures|rain)|'
  r'(feel|feels|feeling) freezing|'
  r'(fell|fallen) (in|into) (the |a )(water|river|lake|sea|pond)|'
  r'(pulled|rescued) (him |her |them )?(from|out of) (the |a |an )?'
  r'((ice )?cold |icy |freezing )?(water|river|lake|sea|pond)|'
  // A person: "the water is freezing" says nothing about them.
  "(he|she|they|we|i|who|man|woman|boy|girl|child|kid|son|daughter|baby|"
  'friend|husband|wife|partner|mom|mum|mother|dad|father|grandma|'
  "grandmother|grandpa|grandfather|brother|sister|person|neighbou?r)('s|'re|"
  r"'m| is| are| am| was| were) (really |so |very )?(freezing|ice cold)|"
  r'(im|hes|shes|theyre) (really |so |very )?freezing)'
  r'(?! (cold )?(water|pack|towel|drink))\b',
  caseSensitive: false,
);

/// The question says it is hot around the person.
final _hotAround = RegExp(
  '炎天下|猛暑|真夏|夏の|夏に|暑さ(で|対策|と|や|、|に|への)|暑い日|暑い中|日なた|日向|直射日光|'
  r'\b(hot (day|weather|sun|summer)|(in|from|by|of) (the|this) (heat|sun)|'
  r'heat ?wave|summer)\b',
  caseSensitive: false,
);

/// The question names heat illness itself: the cooling line stays and the
/// warming line goes, whatever else is said ("heat stroke or
/// hypothermia?"), but not when it is denied: 「熱中症じゃなくて」, "I don't
/// think it's heat stroke". Only clear denials count: 「熱中症じゃないでしょ
/// うか」 and 「熱中症じゃない？」 ask or suspect it, so they do name it.
/// Denials the pattern does not know ("not heat exhaustion or heat stroke")
/// count as naming it too.
final _heatIllness = RegExp(
  '(熱中症|熱射病|日射病|熱疲労|熱中省|熱中小|ねっちゅうしょう|ねっちゅう症)'
  '(?!とは(違|ちが)(う(?!？|[?]|か|の)|い(?!ます(か|よね)|ません))|'
  '(じゃ|では|でも|で)(なく|ありませんでした(?!か)|ない(と思(う(?!？|[?]|か|の|ん)|い(?!たい)|って)|のに|みたい(?!？|[?]|で|に))|なさそう|ありません(?!か|よね|でし)|'
  r'ない(です)?([。、]|し|が|けど|から|ので(?!は|し|す)|$)))|'
  r"(?<!\b(not|isn't|isnt|wasn't|no|without|rather than|"
  r"(don't|dont|do not) think (it's|its|it is|this is|that's|he has|she has|they have)|"
  r"(doesn't|doesnt|does not|don't|didn't) have|(can't|cant|cannot) be) (a |an )?)\b"
  r'(heat[ -]?stroke|heat[ -]exhaustion|heat[ -]illness|'
  r'sun[ -]?stroke|hyperthermi\w*)',
  caseSensitive: false,
);

/// Whether the question is about someone who is cold and must not be
/// cooled. [questionTexts] is the question and, if there is one, its
/// translation.
bool aboutColdPerson(List<String> questionTexts) {
  if (namesHeatIllness(questionTexts)) return false;
  final texts = _plain(questionTexts);
  return texts.any(_cold.hasMatch) ||
      texts.any(_maybeCold.hasMatch) && !texts.any(_hotAround.hasMatch);
}

/// Whether the question names heat illness and does not clearly deny it.
/// Chills come with heat stroke too, so words for cold change nothing.
bool namesHeatIllness(List<String> questionTexts) =>
    _plain(questionTexts).any(_heatIllness.hasMatch);

List<String> _plain(List<String> texts) => [
  for (final t in texts) t.replaceAll('’', "'"),
];

/// The person is being cooled, sweats or has a fever: wrapping them up may
/// harm. These words hide only the [warmingLines], never a cooling line.
final _notToWarm = RegExp(
  '冷やし(?!てしま|中華)|冷やす(?!の[をは]防)|汗で(びしょ|びっしょ|ずぶ|濡れ|ぬれ)|汗びっしょ|'
  'サウナ|のぼせ|熱があ(?!りま?せん)|高熱|発熱(?!カイロ|シート|素材)|'
  '熱(が|を|は)(出|だ)|高い熱|熱[がは]?(3[89]|4[0-2])|(3[89]|4[0-2])(\\.\\d)?度の熱|'
  '体温[がはも]?(3[89]|4[0-2])|(3[89]|4[0-2])(\\.\\d)?度あ|インフル|熱けいれん|'
  '保冷剤|氷水(で|に入れ)|体が熱い|'
  r'sauna|sweat(?!er|shirt|pants|suit)|(?<!\bno )fever|(?<!n)ice (bath|pack)|'
  r'cool(ed|ing)? (him|her|them|down)|overheat|'
  r'\b(his|her|my|their|body|a) temp(erature)? (of |is |was )?(3[89]|4[0-2]|10[0-6])|a high temp|'
  r'\bflu\b|heat cramp|skin is hot',
  caseSensitive: false,
);

/// The lines to show of those that [matched] the question, without the ones
/// that could harm. [questionTexts] as for [aboutColdPerson].
///
/// - No [coolingLines] for a person who is cold.
/// - No [warmingLines] when a cooling line shows (never both), when the
///   question names heat illness, or has a word of [_notToWarm].
List<Alert> linesWithoutHarm(List<Alert> matched, List<String> questionTexts) {
  final cold = aboutColdPerson(questionTexts);
  final cooling = !cold && matched.any((l) => coolingLines.contains(l.id));
  final noWarming =
      cooling ||
      namesHeatIllness(questionTexts) ||
      questionTexts.any(_notToWarm.hasMatch);
  return gasLinesFirst([
    for (final l in matched)
      if (!(cold && coolingLines.contains(l.id)) &&
          !(noWarming && warmingLines.contains(l.id)))
        l,
  ]);
}

final _heatPage = RegExp(
  '熱中症|熱射病|熱疲労|暑熱|heat[ -]?stroke|heat[ -](exhaustion|illness|injur)',
  caseSensitive: false,
);

/// A page about heat illness, by its title or heading, from any guide.
/// These say to cool the person, so the AI must not see them for someone
/// who is cold. Pages that only mention it in the text stay.
bool heatIllnessPage(Passage p) => [
  p.source.title,
  p.heading,
  p.originalHeading ?? '',
].any(_heatPage.hasMatch);
