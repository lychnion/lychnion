import 'knowledge_package.dart';
import 'safety_line_ids.dart';
import 'subjects.dart';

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
  r'heat ?wave|summer)\b|'
  '$_boiling',
  caseSensitive: false,
);

/// "It's boiling out here", not "the kettle is boiling" nor "it's boiling hot
/// tea".
const _boiling =
    r"\bit('?s| is| was) (so |really |absolutely )?boiling (hot )?"
    r'(out|outside|in here|today)\b(?! (on|of) the\b)';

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
      questionTexts.any(_hotOnlyBelow) ||
      (texts.any(_maybeCold.hasMatch) ||
              alerts.any((l) => warmingLines.contains(l.id))) &&
          !texts.any(_hotAround.hasMatch);
}

/// Heat in the low country, said by someone on a mountain: 「下界は猛暑だった
/// のに」, "it was hot in the valley". Only places that cannot also be on the
/// mountain, and no towns: 「街は猛暑」 is said by someone in that town.
final _heatBelow = RegExp(
  '((下界|平地|麓|ふもと)(は|では|が|の)|(?<=^|[、。 　])下(は|では))'
  '[^、。 　]{0,6}?(猛暑日?|炎天下|真夏日|暑(かった|さ|い|く)?)|'
  r"\b(it('s| is| was) )?((boiling|so|very|really) )?"
  r'(hot( day| weather)?|heat ?wave|boiling) '
  r'(down below|(down )?in the (valley|lowlands)|'
  r'at (the trailhead|sea level|the (foot|bottom) of the mountain))\b',
  caseSensitive: false,
);

/// The person is up on the mountain.
final _highUp = RegExp(
  '山頂|頂上|山の上|稜線|尾根|山小屋|富士山|'
  r'\b(up here|summit|ridge|peak|(on|up) the mountain|mountain hut)\b',
  caseSensitive: false,
);

/// They came down again, so the heat below may be where they are.
final _cameDown = RegExp(
  '下山|下りた|下りて|降りた|降りて|'
  r'\b(down here|(came|come|got|went|back|climbed|hiked) down|descended)\b',
  caseSensitive: false,
);

/// Wet or cold. Not 震え or "shivering" alone: also seen with heat stroke.
final _wetOrCold = RegExp(
  '雨|濡れ|ぬれ|ずぶ|びしょ|寒|冷え|冷たく|'
  r'\b(rain|soaked|wet|cold)\b',
  caseSensitive: false,
);

/// The question names heat only for the low country, while the person is up on
/// the mountain and wet or cold: 「下界は猛暑だったのに」 took someone soaked by
/// rain for a heat patient (lychnion/lychnion#213). All of it must be said,
/// and nothing else may speak of heat, sweat, fever or cooling: a hit hides
/// the line on heat stroke. 夏 may stay, as in 「夏の富士山」.
bool _hotOnlyBelow(String question) {
  final text = _plain([question]).single;
  if (!_heatBelow.hasMatch(text)) return false;
  final rest = text
      .replaceAll(_heatBelow, ' ')
      .replaceAll(RegExp(r'夏|\bsummer\b', caseSensitive: false), ' ');
  return _highUp.hasMatch(rest) &&
      _wetOrCold.hasMatch(rest) &&
      !_cameDown.hasMatch(rest) &&
      !_mentionsHeat.hasMatch(rest) &&
      !_hotOutside.hasMatch(rest) &&
      !_notToWarm.hasMatch(rest);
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
bool heatIllnessPage(Passage p) => _names(p).any(_heatPage.hasMatch);

/// The sentences and list items of [text], each with the space after it. The
/// English originals break their lines within a sentence.
Iterable<String> _sentences(String text) => RegExp(r'[^\n。.]*[。.]?\s*')
    .allMatches(
      text.replaceAll(RegExp(r'(?<![.:;。\n])\n(?=[a-z]|\((?!\d))'), ' '),
    )
    .map((m) => m[0]!)
    .where((s) => s.isNotEmpty);

/// The sentence warns of something rather than advising it, or advises it only
/// for a person who can swallow.
final _warns = RegExp(
  'いけ(ません|ない)|ないで|ないよう|(え|せ|わ)(ない|ません|ず)|'
  '(ては|では)(なら|だめ|ダメ|駄目)|禁止|禁物|控え|やめ|中止|避け|'
  // Not the reason for the advice: 「低体温症の危険があるので」.
  '危険(?!(性)?が(ある|あり)?(ため|ので|から|ます(ので|から)))|'
  'すぎ|悪化(?!する前)|意識が(ない|なく)|意識があ|意識がはっきり|飲み込め|'
  r"n't\b|\b(not|cannot|never|avoid\w*|dangerous|unconscious|conscious|alert|"
  r'(?<!\bkeep (him|her|them) )awake|swallow|'
  r'(?<!\bbefore (it|they|he|she) gets? )worse|will make|'
  r'(no|nothing|without)( \w+)? (food|drinks?|liquids?|fluids?|exercise|'
  r'by mouth|to (eat|drink)))\b',
  caseSensitive: false,
);

/// Says to cool a person, or to take them to a cool place.
final _cools = RegExp(
  '(体|からだ|身体|全身|患者|本人)を(すばやく|よく|早く)?冷や'
  '(します|しま|す[：:。]|し、|せ|してください|してあげ)|'
  '涼しい(場所|所|ところ|部屋|日陰)((に|へ)(移|避難|運|連れ)|で休)|'
  r'\b(move|get|take|bring) (him|her|them|the (person|casualty|victim|patient)) '
  r'(in)?to (a |an |the )?(cool|cooler|shade|shaded|shady)\b|'
  r"\bcool ((him|her|them|the (person|casualty|victim)(?!'s)|the body|"
  r"(the )?(person|casualty|victim)'s body)\b)(?! part)",
  caseSensitive: false,
);

/// Says not to cool the person. Narrower than [_warns]: 「意識がない場合は、
/// 体を冷やします」 is advice.
final _notCool = RegExp(
  "冷やさ|冷やしては|冷やしすぎ|冷やすと|ないで|n't\\b|\\b(not|never|avoid\\w*)\\b",
  caseSensitive: false,
);

/// What cools a cold person further, in advice on keeping warm. Not wet
/// towels or an airy place, which are ways to cool someone.
final _wetOrWind = RegExp(
  '(服|風|汗|雨|雪|水)(は|が|も)|(服|雨)で|(ぬれ|濡れ)た(衣|服|まま|もの|靴|下着)|'
  r'\b(wind|sweat|rain|water|cloth(es|ing)) ((can|will|may) )?cools?\b|'
  r'\bwet (cloth(es|ing)|boots|socks|gloves)\b',
  caseSensitive: false,
);

/// A page the AI must not see for someone who is cold, from any guide: one on
/// heat illness ([heatIllnessPage]), or a passage that says to cool a person
/// (too much water: "move the person to a cool, shaded area"). The AI told a
/// shivering, confused person to go into the shade (lychnion/lychnion#205).
/// Never a page on hypothermia or frostbite, nor one of [urgentPage].
bool coolingPage(Passage p) =>
    heatIllnessPage(p) ||
    !coldPage(p) &&
        !urgentPage(p) &&
        _plain([p.text, p.original ?? ''])
            .expand(_sentences)
            .any(
              (s) =>
                  _cools.hasMatch(s) &&
                  !_notCool.hasMatch(s) &&
                  !_wetOrWind.hasMatch(s),
            );

/// Says to move the body to get warm.
final _exercise = RegExp(
  '(体|からだ|身体)を動か(して|させ|しま)|運動(を)?させ|歩かせ(て|ま)|'
  r'\bexercise (mild|them\b|him\b|her\b|the (person|casualty|patient|victim))|'
  r'\bby exercising\b|\bkeep (him|her|them) moving\b|\bwalk around\b',
  caseSensitive: false,
);

/// Says to give a person food or drink. The gaps are short on purpose: a
/// longer one also reaches other things, and is slow on a very long line.
final _feeds = RegExp(
  '(飲み物|飲料|水分|食べ物|食事|お茶|スープ)[^。]{0,8}(与え|飲ませ|とらせ|取らせ)|'
  '水を(少しずつ|たくさん)?(与え|飲ませ)|'
  r'\b(provide|providing|give|giving|offer|offering)\b[^.]{0,30}'
  r'\b(food|liquids?|fluids?|drinks?|tea|soup)\b',
  caseSensitive: false,
);

/// The text of a page as the AI reads it for someone who is cold. A page on
/// hypothermia or frostbite loses the sentences and list items that say to
/// exercise, or to give food or drink: the guides mean people who are awake,
/// but the AI repeated it for people who were limp or did not wake up
/// (lychnion/lychnion#205). Other pages stay whole: for dehydration, drinking
/// is the treatment. The source shown to the user is always whole.
///
/// Known: only common wordings, and not what a page says to do for oneself
/// ("consume hot drinks").
String textForColdPerson(Passage p, String text) {
  if (!coldPage(p)) return text;
  // What stands below "Do not:" is a warning too, up to an empty line or the
  // next heading: without it "give food" would read as advice.
  var below = false;
  bool warned(String s) {
    final plain = _plain([s]).single;
    final warns = _warns.hasMatch(plain);
    if (_listHeading.hasMatch(plain)) below = warns;
    if (warns && _bareLine.hasMatch(plain)) below = true;
    final result = warns || below;
    if (_emptyLine.hasMatch(s)) below = false;
    return result;
  }

  final kept = [
    for (final s in _sentences(text))
      if (warned(s) || !_exercise.hasMatch(s) && !_feeds.hasMatch(s)) s,
  ].join().trimRight();
  return kept.isEmpty ? text : kept;
}

/// Starts a list: "Do not:", 「次のことはしてはいけません。」.
final _listHeading = RegExp(
  r'[:：]\s*$|次の|(?<!度)以下|\bfollowing\b',
  caseSensitive: false,
);

/// A line that is neither a sentence nor an item: 「避けること」.
final _bareLine = RegExp(
  r'^(?!\s*([・•●▪‣*\-–×①-⑳]|[(（]?[0-9０-９]+[.．)）]))[^。.]*\n\s*$',
  caseSensitive: false,
);

final _emptyLine = RegExp(r'\n\s*\n');

/// The question mentions heat in any way, also a hot bath or drink. Not when
/// it only says that the heating is off, or that there is no fever, nor in
/// names (熱海, 夏美, 日向市).
final _mentionsHeat = RegExp(
  '暑|熱(?!海|(は|が|も)?(ない|なく|なし|ありません))|夏(?!美|子|希|樹|帆)|汗|'
  '日差し|日射|日なた|日向(?!市|灘|子)|'
  r'\b(hot|hotter|heat ?stroke|sun|sunny|sunstroke|summer|'
  r'(?<!\b(no|without) )heat(?! ((is|was|went|has been) )?(off|out)\b)|'
  r'sweat(?!er|shirt|pants|suit)\w*|burning|boiling|overheat\w*)\b',
  caseSensitive: false,
);

/// Whether to add pages on hypothermia to those the question finds. [alerts]
/// are the lines that show for it.
///
/// Only with a line that tells to warm the person, not for every question on
/// cold: "how do I clear the roof of snow?" lost its answer to these pages.
/// That line also shows for some people with heat illness (shivering, cold
/// hands, wet clothes), and the AI then told them to warm up. So not when the
/// question mentions heat, unless it has a word for cold of its own. This
/// changes no safety line.
bool addColdPages(List<String> questionTexts, List<Alert> alerts) =>
    alerts.any((l) => warmingLines.contains(l.id)) &&
    aboutColdPerson(questionTexts, alerts) &&
    (aboutColdPerson(questionTexts) ||
        !_plain(questionTexts).any(_mentionsHeat.hasMatch));

/// Finds the pages on hypothermia, together with the question. The user's own
/// words (wet, shivering, confused) find pages on other illnesses, or none.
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
/// Known: someone who is cold on a hot day counts as hot, unless the heat is
/// only below the mountain ([_hotOnlyBelow]): soaked by rain, after a long swim, in the night after, in a cold store or in a room heated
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
  r'burning up(?! (the|our|all|wood|logs|furniture|fuel)\b))\b|'
  '$_boiling',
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

/// A page about hypothermia or frostbite, by its title or heading.
bool coldPage(Passage p) => _names(p).any(_coldPage.hasMatch);

List<String> _names(Passage p) => [
  p.source.title,
  p.heading,
  p.originalHeading ?? '',
];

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

final _cprPage = RegExp(
  '一次救命|心肺蘇生|胸骨圧迫|心臓マッサージ|人工呼吸|心停止|(?<![a-z])AED(?![a-z])|ＡＥＤ|'
  r'\b(CPR|cardiac arrest|resuscitat\w*|rescue breath\w*)\b',
  caseSensitive: false,
);

final _bleedingPage = RegExp(
  '出血|止血|\\b(bleeding|ha?emorrhage)\\b',
  caseSensitive: false,
);

/// A page on carbon monoxide, on someone who does not breathe or respond, or
/// on bleeding, by its title or heading. They come before the pages on hypothermia
/// and go last when the prompt is too long.
bool urgentPage(Passage p) => _names(p).any(
  (n) =>
      _gasPage.hasMatch(n) || _cprPage.hasMatch(n) || _bleedingPage.hasMatch(n),
);

/// Whether a page is about the danger of one of [lines], by its title or
/// heading: the tsunami pages when that line shows. Not snow: those pages are
/// on clearing roofs and stuck cars, and a line has its own page.
bool Function(Passage) sameDangerPage(List<Alert> lines) {
  final dangers = {
    for (final l in lines) ...hazardsIn('${l.source.title} ${l.text}'),
  }..remove('snow');
  return (p) =>
      dangers.isNotEmpty &&
      _names(p).any((n) => hazardsIn(n).any(dangers.contains));
}

/// Illnesses with pages of their own that people can have in the cold.
/// The words asked for also know a height from 2,000 metres: people describe
/// the symptoms and where they are, not the illness.
final _otherIllness = [
  (
    asked: RegExp(
      r'高山病|山酔い|高地|標高|\baltitude\b|\bmountain sickness\b|'
      r'(?<![0-9０-９])[2-8２-８][,，]?[0-9０-９]{3} ?(m\b|ｍ|メートル|met(er|re)s?\b)|'
      r'\b[0-9]{1,2},?[0-9]{3} ?(ft|feet)\b',
      caseSensitive: false,
    ),
    page: RegExp(
      r'高山病|高地|\b(altitude|mountain sickness)\b',
      caseSensitive: false,
    ),
  ),
  (
    asked: RegExp(r'脱水|\bdehydrat\w*', caseSensitive: false),
    page: RegExp(r'脱水|\bdehydrat\w*', caseSensitive: false),
  ),
];

/// Whether the question is about the illness the page is about, by its title
/// or heading: "he has altitude sickness on a snowy mountain" needs the page
/// that says to go down at once.
bool Function(Passage) namedIllnessPage(List<String> questionTexts) {
  final named = [
    for (final i in _otherIllness)
      if (questionTexts.any(i.asked.hasMatch)) i.page,
  ];
  return (p) => named.any((i) => _names(p).any(i.hasMatch));
}

/// A page the AI must not see for someone who is too hot, from any guide:
/// one about hypothermia or frostbite by its title or heading, or a passage
/// that says to warm the person (altitude sickness: "provide warmth by using
/// blankets"). The whole passage goes, with its other advice: one on
/// dehydration also says to drink, as the pages on heat illness do.
///
/// Never a page on heat illness (「厚着を避け」), nor one with carbon monoxide
/// in its title or heading: its other advice saves lives, also in summer.
bool warmingPage(Passage p) {
  if (_names(p).any(_gasPage.hasMatch) || heatIllnessPage(p)) return false;
  return coldPage(p) || _plain([p.text, p.original ?? '']).any(_warms.hasMatch);
}
