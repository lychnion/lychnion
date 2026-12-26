import 'knowledge_package.dart';
import 'safety_line_ids.dart';

export 'safety_line_ids.dart';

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
/// hypothermia?"), but not for 「熱中症じゃなくて」 or "not heat stroke".
/// Only a few denials count: 「熱中症じゃないでしょうか」 and
/// 「熱中症じゃない？」 ask or suspect it, so they do name it. "I don't think
/// it's heat stroke" names it too, on purpose: people say that of someone
/// who turns out to have it, and need the cooling line.
final _heatIllness = RegExp(
  '(熱中症|熱射病|日射病|熱疲労|熱中省|熱中小|ねっちゅうしょう|ねっちゅう症)'
  '(?!(じゃ|では|でも|で)(なく|なさそう|ありません(?!か|よね|でし)|'
  r'ない(です)?([。、]|し|が|けど|から|ので(?!は|し|す)|$)))|'
  r"(?<!\b(not|isn't|isnt|wasn't|no|without) (a )?)\b"
  r'(heat[ -]?stroke|heat[ -]exhaustion|heat[ -]illness|'
  r'sun[ -]?stroke|hyperthermi\w*)',
  caseSensitive: false,
);

/// Whether the question is about someone who is cold and must not be
/// cooled. [questionTexts] is the question and, if there is one, its
/// translation, [alerts] the lines that show for it. A line that tells to
/// warm the person knows more words for cold, but like [_maybeCold] it
/// counts only when [_hotAround] finds nothing: it also shows for someone in
/// wet clothes who collapsed in summer.
bool aboutColdPerson(
  List<String> questionTexts, [
  Iterable<Alert> alerts = const [],
]) {
  if (namesHeatIllness(questionTexts)) return false;
  final texts = _plain(questionTexts);
  return texts.any(_cold.hasMatch) ||
      (texts.any(_maybeCold.hasMatch) ||
              alerts.any((l) => warmingLines.contains(l.id))) &&
          !texts.any(_hotAround.hasMatch);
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
  '保冷剤|氷水(で|に入れ)|体が熱い|冷暖房|冷たいタオル|冷却シート|氷枕|'
  r'sauna|sweat(?!er|shirt|pants|suit)|(?<!\bno )fever|(?<!n)ice (bath|pack)|'
  r'cool(ed|ing)? (him|her|them|down)|overheat|'
  r'\b(his|her|my|their|body|a) temp(erature)? (of |is |was )?(3[89]|4[0-2]|10[0-6])|a high temp|'
  r'\bflu\b|heat cramp|skin is hot|'
  'frozen bottle|cold (towel|pack|drink|compress)',
  caseSensitive: false,
);

/// The lines to show of those that [matched] the question, without the ones
/// that could harm. [questionTexts] as for [aboutColdPerson].
///
/// - No [coolingLines] for a person who is cold.
/// - No [warmingLines] when a cooling line shows (never both), when the
///   question names heat illness, says it is very hot ([saysHot]), or has a
///   word of [_notToWarm].
List<Alert> linesWithoutHarm(List<Alert> matched, List<String> questionTexts) {
  final cold = aboutColdPerson(questionTexts);
  final cooling = !cold && matched.any((l) => coolingLines.contains(l.id));
  final noWarming =
      cooling ||
      namesHeatIllness(questionTexts) ||
      saysHot(questionTexts) ||
      questionTexts.any(_notToWarm.hasMatch);
  return gasLinesFirst([
    for (final l in matched)
      if (!(cold && coolingLines.contains(l.id)) &&
          !(noWarming && warmingLines.contains(l.id)))
        l,
  ]);
}

final _tsunami = RegExp(r'津波|\btsunamis?\b', caseSensitive: false);

/// The safety lines for a question, in the order they are shown: of [all]
/// lines those that [matched], as [linesWithoutHarm] leaves them, and
///
/// - with a line that tells to warm the person, also the [tsunamiLines] when
///   the question names a tsunami: "tsunami warning, my daughter is wet and
///   shivering" must not only say to wrap up. Their own words need an
///   earthquake too. They keep their place in the guide, above that line.
/// - the [avalancheLines] above the line on 119 and an AED and the one that
///   tells to warm: digging out cannot wait. Not above the line on fresh air:
///   the avalanche words also match a car stuck in snow when there is an
///   avalanche warning.
/// - the [lostLines] after all others, also those of other guides: walking
///   back can wait, an exhaust pipe under snow, thunder or a person who cannot
///   stop shivering cannot.
List<Alert> safetyLines(
  List<Alert> all,
  List<Alert> matched,
  List<String> questionTexts,
) {
  var lines = linesWithoutHarm(matched, questionTexts);
  if (lines.any((l) => warmingLines.contains(l.id)) &&
      questionTexts.any(_tsunami.hasMatch)) {
    lines = linesWithoutHarm([
      for (final l in all)
        if (matched.contains(l) || tsunamiLines.contains(l.id)) l,
    ], questionTexts);
  }
  final at = lines.indexWhere(
    (l) => l.id == noResponseLine || warmingLines.contains(l.id),
  );
  if (at >= 0) {
    bool late(Alert l) => avalancheLines.contains(l.id);
    lines = [
      ...lines.take(at),
      ...lines.skip(at).where(late),
      ...lines.skip(at).where((l) => !late(l)),
    ];
  }
  bool lost(Alert l) => lostLines.contains(l.id);
  return [...lines.where((l) => !lost(l)), ...lines.where(lost)];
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

/// Says to cool a person, or to take them to a cool place.
final _cools = RegExp(
  '(体|からだ|身体|全身|患者|本人)を(すばやく|よく|早く)?冷や(し|す|せ)|'
  '涼しい(場所|所|ところ|部屋|日陰)(に|へ)(移|避難|運|連れ)|'
  r'\bmove ((him|her|them|the \w+) )?to (a |an )?(cool|cooler|shaded|shady)\b|'
  r"\bcool ((him|her|them|the (person|casualty|victim|body)|"
  r"(the )?(person|casualty|victim)'s body)\b)",
  caseSensitive: false,
);

/// A page the AI must not see for someone who is cold, from any guide: one on
/// heat illness ([heatIllnessPage]), or a passage that says to cool a person
/// (too much water: "move the person to a cool, shaded area"). The AI told a
/// shivering, confused person to go into the shade (lychnion/lychnion#205).
bool coolingPage(Passage p) =>
    heatIllnessPage(p) ||
    _plain([p.text, p.original ?? '']).any(_cools.hasMatch);

/// Says to move the body to get warm.
final _exercise = RegExp(
  '(体|からだ|身体)を動か(して|させ|しま)|運動(を)?させ|'
  r'\bexercise (mild|them\b|him\b|her\b|the (person|casualty|patient|victim))|'
  r'\bby exercising\b',
  caseSensitive: false,
);

/// Says to give a person food or drink.
final _feeds = RegExp(
  '(飲み物|水分|食べ物|水|お湯)を[^。]*(与え(?!る?と)|飲ませ|とらせ|取らせ)|'
  r'\b(provid|giv|offer)(e|ing)?\b.*\b(food|liquids?|fluids?|drinks?|water)\b(?! will make)',
  caseSensitive: false,
);

/// Says that a person must not be given it, or only when they can swallow.
final _feedsWithCare = RegExp(
  'いけません|ないで|意識があ|意識がはっきり|飲み込め|'
  r"\b(not|don't|never|conscious|alert|awake|swallow)\b",
  caseSensitive: false,
);

/// [text] of a passage as the AI reads it for someone who is cold: without
/// the sentences and list items that say to exercise, or to give food or
/// drink. The guides say so for people who are awake, but the AI repeated it
/// for people who were limp or did not wake up (lychnion/lychnion#205). The
/// rest of such a passage (dry clothes, shelter) stays, and the source shown
/// to the user is whole.
String forColdPerson(String text) =>
    text.replaceAllMapped(RegExp(r'[^\n。.]*[。.]?\n?'), (m) {
      final part = m[0]!;
      final harms =
          _exercise.hasMatch(part) ||
          _feeds.hasMatch(part) && !_feedsWithCare.hasMatch(part);
      return harms ? '' : part;
    }).trimRight();

/// Added to the search when a line tells to warm the person: their own words
/// (wet, shivering, confused) find pages on other illnesses, or none.
const warmingSearch = '低体温症の人の手当て 保温';

/// The question is about hypothermia or frostbite itself.
final _coldIllness = RegExp(
  r'低体温|凍傷|\b(hypotherm|frostbit)\w*',
  caseSensitive: false,
);

/// Whether the question is about someone who may be too hot, so that warming
/// them could harm. [lines] are the safety lines the answer shows.
///
/// It names heat illness, shows a line that tells to cool, or [saysHot]. Not
/// when the person is cold ([aboutColdPerson]), or when the question names
/// hypothermia or frostbite: "heat stroke or hypothermia?" needs the pages on
/// both.
bool aboutHotPerson(List<String> questionTexts, List<Alert> lines) =>
    !_plain(questionTexts).any(_coldIllness.hasMatch) &&
    !aboutColdPerson(questionTexts) &&
    (namesHeatIllness(questionTexts) ||
        lines.any((l) => coolingLines.contains(l.id)) ||
        saysHot(questionTexts));

/// Whether the question says it is very hot around the person, or that they
/// are "burning up". Not when the person is cold ([aboutColdPerson]) or fell
/// into water, or when it names hypothermia or frostbite.
///
/// [questionTexts] starts with the question as typed. Only there a
/// temperature counts: the translation of "38 outside" (perhaps Fahrenheit)
/// can be 「外は38度」.
///
/// Known: someone who is cold on a hot day counts as hot: soaked by rain,
/// after a long swim, in the night after, in a cold store or in a room heated
/// to 35 °C.
bool saysHot(List<String> questionTexts) {
  final texts = [
    for (final t in _plain(questionTexts))
      t.replaceAllMapped(
        RegExp('[０-９．]'),
        (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xFEE0),
      ),
  ];
  return (texts.any(_hotDay.hasMatch) || _hotOutside.hasMatch(texts.first)) &&
      !texts.any(_intoWater.hasMatch) &&
      !texts.any(_coldIllness.hasMatch) &&
      !aboutColdPerson(questionTexts);
}

/// It is very hot around the person. Those words of [_hotAround] that nobody
/// uses for warming a cold person: not the sun (「日なたで温める」, "sit in
/// the sun to warm up"), nor summer (soaked by rain on a mountain).
final _hotDay = RegExp(
  '炎天下|猛暑|暑さ(で|対策|と|や(?!寒)|、|に|への)|暑い日|暑い中|'
  r'\b(hot (day|weather|sun)|heat ?wave|'
  r'(in|from) (the|this) heat(?! (of|from|lamp|pack|pad|vent|blanket)\b)|'
  r'burning up(?! (the|our|all|wood|logs|furniture|fuel)\b))\b',
  caseSensitive: false,
);

/// A temperature outside or of a room, 35 to 42 °C, in Japanese only.
///
/// None in English, because a cold person must not lose the advice to warm
/// up: "38 outside" may be Fahrenheit, which is cold, a number of people, or
/// the temperature of a body. Nor with 今日: a body or a bath.
final _hotOutside = RegExp(
  '(外|気温|室温)[はがも]?約? ?(3[5-9]|4[0-2])(\\.\\d)? ?(度|℃|°c)',
  caseSensitive: false,
);

/// The water words of [_maybeCold], and more ways to fall in. Its others
/// (凍え, "he's freezing") are also said of the chills of heat stroke.
final _intoWater = RegExp(
  '冷たい(海|川)|(川|海|池|湖|水路|プール)(に|へ)(落ち|転落)|'
  r'\boverboard\b|'
  r'\b(fell|fallen) (in|into) (the |a )'
  r'(water|river|lake|sea|pond|canal|stream)\b|'
  r'\b(pulled|rescued) (him |her |them )?(from|out of) (the |a |an )?'
  r'((ice )?cold |icy |freezing )?(water|river|lake|sea|pond|canal|stream)\b',
  caseSensitive: false,
);

final _coldPage = RegExp('低体温|凍傷|保温|hypotherm|frostbit', caseSensitive: false);

/// Says to warm a person.
final _warms = RegExp(
  '(体|からだ|全身|手足|患者|本人)を(温|暖)|(温|暖)かく(保|し)|体温を保|厚着|'
  '毛布[^。]{0,20}(温|暖|くる|包|覆|巻|羽織|掛け|かけ)|'
  r"\bkeep(ing)? ((him|her|them|the \w+) )?(still and )?warm\b|"
  r"provide warmth|(person|casualty|victim)'s warmth|"
  r'\b(cover|wrap) (\w+ ){1,2}(in|with) (a )?blankets?\b',
  caseSensitive: false,
);

final _gasPage = RegExp('一酸化炭素|carbon monoxide', caseSensitive: false);

/// A page about carbon monoxide, by its title or heading.
bool gasPage(Passage p) =>
    [p.source.title, p.heading, p.originalHeading ?? ''].any(_gasPage.hasMatch);

/// A page the AI must not see for someone who is too hot, from any guide:
/// one about hypothermia or frostbite by its title or heading, or a passage
/// that says to warm the person (altitude sickness: "provide warmth by using
/// blankets"). The whole passage goes, with its other advice: one on
/// dehydration also says to drink, as the pages on heat illness do.
///
/// Never a page on heat illness (「厚着を避け」), nor one with carbon monoxide
/// in its title or heading: its other advice saves lives, also in summer.
bool warmingPage(Passage p) {
  final names = [p.source.title, p.heading, p.originalHeading ?? ''];
  if (gasPage(p) || heatIllnessPage(p)) return false;
  return names.any(_coldPage.hasMatch) ||
      _plain([p.text, p.original ?? '']).any(_warms.hasMatch);
}
