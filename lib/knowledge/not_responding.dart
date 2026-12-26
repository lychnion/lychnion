import 'knowledge_package.dart';
import 'safety_line_ids.dart';

/// Someone does not respond or breathe, as people type it.
///
/// Not 息ができない or "can't breathe", which people who are awake say too.
final _out = RegExp(
  '意識(が|は|も)?(ない|無い|なし|無し|なく|無く|ありません|戻らな|不明|失|を失(?!いかけ|いそう)|うしな)|いしき(が)?な|'
  '気(を)?失(?!い(かけ|そう))|(気絶|失神)(?!し(そう|かけ)|から)|無反応|ぴくりとも|ピクリとも|びくとも|動いて(い)?(ない|ません)|反応(が|は|も)?(ない|無い|なし|無し|なく|しな|しません|ありません|せん|うす|薄)|(答え|こたえ)(ない|ません)|'
  '(返事|応答|返答)(が|は|も|を)?(ない|無い|なし|なく|しな|しません|せん|ありません)|'
  '(起き|おき)(ない|な(?=かった)|ません|ん(?!だ|で)|ひん|へん)|目(を|も)?(開け|あけ|覚まさ)(ない|ません|ん(?!だ|で))|'
  '目(が|も)?(覚め|さめ)(ない|ません)|動か(ない|なく|ん(?!だ|で)|ひん)|ぐったり|'
  '((?<!窒)息|いき)(を|が|も|は)?(して(い)?(ない|ません|なく|ねえ|へん)|してな|しとら|しない|とま|止ま|ない|無い|なし|無し)|'
  '呼吸(を|が|も|は)?(して(い)?(ない|ません|なく)|してな|ない|なし|無し|なく|とま|止ま|ありません)|'
  '脈(が|も|は)?(ない|なし|無|ありません|触れ)|心臓(が|も)?(とま|止ま)|心肺停止|心停止|白目|力が抜け|泣かなく|'
  r"\b(unconc?s?c?ious|unresponsive|out cold|passed out|fainted|blacked out|knocked out|limp|"
  r'lifeless|floppy|lost consciousness|no (pulse|response|reaction|heartbeat|breathing|breath|crying)|'
  r'stopped (breathing|responding|moving|coughing|crying)|cardiac arrest|'
  r"(not|isn't|isnt|aint|ain't|wasn't|wasnt|doesn't|doesnt|don't|dont|never) "
  r'(really |even |properly |currently )?'
  r'(breath\w*|respond\w*|react\w*|mov(e|ing)|wak\w*|answer\w*|conscious|awake)|no longer (breath|respond|react|mov|answer)\w*|'
  r"(won't|wont|can't|cant|cannot|can not|couldn't|couldnt) "
  r'(get (him|her|them) to )?wake\b|'
  r"(won't|wont) (respond|answer|react|move|open|come (to|round|around|back))|"
  r"(hasn't|hasnt|has not|didn't|didnt) (come|came) (to|round|around|back)|"
  r"(can't|cant|cannot|couldn't) (wake|rouse)|(can't|cant|cannot) find (a|his|her|any) pulse)\b",
  caseSensitive: false,
);

/// The person is awake now. Not what they did before ("he was talking",
/// 「さっきまで話していた」).
final _awake = RegExp(
  '意識(が|は|も)?(ある|あり(?!ません)|有|はっきり|しっかり|もど(った|って|り)|戻(った|って|り)|清明)|'
  '目(が|を|も)?(覚め|さめ|覚まし|さまし|開け|あけ|あい|開い)(た|て(?!な|い?な|くれな))|'
  '起き(た(?!ら)|てる|て(い|き)(る|ます|た)|上が(った|って|れ))|気が(つい|付い)(た|て)|'
  '(話|会話|喋|しゃべ|受け答え|返事|応答|反応)(が|は|も)?(ちゃんと|普通に)?'
  '(せる|せて(い)?(る|ます)|れて(い)?(る|ます)|して(い)?(る|ます)|れる|って(い)?(る|ます)|でき(る|ます|て(い)?(る|ます))|'
  'する|します|あり(?!ません)|ある|普通)|'
  '泣いて(い)?(る|ます)|泣き出し|歩け(る|ます)|歩いて(い)?(る|ます)|元気(です|だ(?!った)|そう|に)|'
  r"\b((?<!\b(not|isn't|isnt|never|yet) )(fully |wide |now |still )?(awake|conscious)|"
  r"(?<!\b(was|were|not|isn't|isnt|been|stopped|just) )talking|"
  r"talks|(?<!\b(was|were|not|isn't|isnt|been|stopped) )speaking|"
  r"(is|he\W?s|she\W?s) up\b(?! (there|on|in|at|to|against))|"
  r"(?<!\b(not|isn't|isnt) )responding (now|again|to me)|responds|"
  r"can (still |now )?(talk|speak|walk)|"
  r"(?<!\b(won't|wont|not|hasn't|hasnt|didn't|didnt|doesn't|doesnt) )"
  r'(came|come|coming|comes) (to|round|around|back)\b(?! (the|a|my|our|his|her|help|us|me|get|you)\b)|'
  r'(?<!\bnever )woke up|(is|are|seems|feels?|feeling) (ok|okay|fine|alright|better|normal)|'
  r"((i|he|she|they)('s|'m|'re)?|im|hes|shes) (now )?(ok|okay|fine|alright)|"
  r"(?<!\b(not|isn't|isnt|stopped) )crying|"
  r'(is|he\W?s|she\W?s) (sitting up|walking|screaming|swearing|laughing|joking))\b',
  caseSensitive: false,
);

/// Signs that someone is awake that may also be said of a person who is not
/// ("sitting in the car"), or who was seen earlier. They make it unclear, and
/// only when nothing says that the person does not respond now.
final _maybeAwake = RegExp(
  '笑って(い)?(る|ます)|笑った|座って|食べ(て|た|られ)|飲んで(い)?る|言って(い)?(る|ます)|言う|言った|目が合|回復|平気|大丈夫(です|だ|って|そう)|'
  '払いのけ|いじって|恥ずかし|起きて|うめ|(息|呼吸)(は|が|も)?(でき(る|ます)|して(い)?(る|ます)(?!の|か|[?？])|戻)|'
  '運ばれ|ことがあ(る|り)|'
  r'\b(smil\w+|laugh\w*|eating|drinking|sitting|asking|asks|says|tells|wants|playing|alert|'
  r"can tell|opened (his|her|their) eyes|eyes (are )?open(ed)?|groan\w*|moan\w*|"
  r'push(ed|es|ing) (my|me|us)|squeez\w+|breathing (fine|ok|okay|normally|again|now|and)|'
  r'last time|recovered)\b',
  caseSensitive: false,
);

/// Something is stuck in the throat.
final _choking = RegExp(
  '(?<!雪[がで])詰ま|つま(っ|ら|る|り(?=そう|か|ま))|詰め(た|て)|喉|のど(?!ちら|こ|れ|の人)|ノド|誤嚥|窒息|(?<!水)(?<!水を)飲み込ん|'
  r'\b(chok\w*|heimlich|throat|swallowed(?! ([a-z]+ ){0,4}(sea|pool)?water)|gagging|cough(ing)? up)\b',
  caseSensitive: false,
);

/// What the 119 line also shows for although nobody lies there without a
/// response: a person who cannot move away, is confused or fears to faint, or
/// a thing that fell over.
final _notLyingThere = RegExp(
  '動け(ない|ません|なく|ん)|もうろう|朦朧|気を失いそう|'
  '(テレビ|(?<![一-龥])木|棚|家具|サーバー?|電柱|塀|看板|冷蔵庫|自転車|バイク|テント|タンス|機|ポール|柱|旗)'
  '(が|は|も)?(急に|突然|全部)?倒れ|倒れた(サーバー?|木(?![一-龥])|棚|自転車|テント)|夢(?!中)|'
  r"\b(can't|cant|cannot|can not|unable to) (move|walk|get up)\b|"
  r'\b(will|might|may|gonna|going to|about to) (go unconscious|pass out|faint|'
  r'black out)\b|\b(confused|drowsy|delirious)\b',
  caseSensitive: false,
);

/// A machine that does not move, which [_out] would take for a person.
final _machine = RegExp(
  '(発電機|エンジン|車|スマホ|テレビ|パソコン|機械|ストーブ|エアコン)(が|は|も)?(急に|全然|まったく)?'
  '(動か|止ま)|'
  r'(?<!\bin (the|a|my|his|her|our) )\b(generator|engine|car|phone|tv|computer|heater|machine) '
  r"((is|has|just|suddenly) )?(not|isn't|isnt|won't|wont|stopped|doesn't)\b",
  caseSensitive: false,
);

final _onlyNotMoving = RegExp(r'動か|\bmov(e|ing)\b', caseSensitive: false);

/// An animal that does not breathe or move. The pages are for people.
final _pet = RegExp(
  '(犬|猫|ねこ|ネコ|いぬ|ハムスター|うさぎ|ウサギ|インコ|小鳥|牛|馬)(が|は|も)?(急に|突然)?'
  '(息|呼吸|動か|ぐったり|倒れ|反応|起き|溺|おぼれ|意識)|'
  r"\b(dog|cat|puppy|kitten|hamster|rabbit|bird|horse|cow|parrot)('s)? "
  r"((is|was|just|suddenly) )?(\w+ and )?(not|isn't|isnt|won't|wont|stopped|collapsed|"
  r"limp|unconscious|unresponsive|drowned|doesn't|doesnt)\b",
  caseSensitive: false,
);

/// A person is meant, also when the question names an animal or a machine:
/// "the horse collapsed on him and he is not breathing".
final _person = RegExp(
  '父|母|夫|妻|兄|姉|弟|妹|息子|娘|子供|子ども|祖|友|さん|ちゃん|じい(?!て|た)|ばあ|おじ|おば|彼|の子|人|下敷き|'
  r'\b(on|on top of|kicked|threw|trampled|crushed) (him|her|me|us|my|our)\b|'
  r'\b(grand\w+|uncle|aunt|neighbou?r|someone|somebody|'
  r'person|people|passenger|driver)\b|'
  r'\b(husband|wife|dad|father|mom|mum|mother|son|daughter|brother|sister|'
  r'friend|man|woman|boy|girl|kid|child|baby|guy|rider|farmer)\b',
  caseSensitive: false,
);

/// May be a person or the animal: "hamster is not moving, is he dead".
final _pronoun = RegExp(
  r'\b(he|she|him|her|his|hes|shes)\b',
  caseSensitive: false,
);

final _unborn = RegExp(
  r'お腹の(赤ちゃん|子)|胎動|\b(unborn|in my (belly|womb))\b',
  caseSensitive: false,
);

/// Confused, but there is an answer: other pages matter more (altitude).
final _confused = RegExp(
  r'もうろう|朦朧|\b(confused|drowsy|delirious)\b',
  caseSensitive: false,
);

/// With [_choking], "not breathing" alone is not sure: people say that of
/// someone who still stands there and needs blows on the back.
final _onlyNoBreath = RegExp(
  '息|呼吸|'
  r"\b((not|isn't|isnt|ain't|aint|stopped|doesn't|doesnt|no) breath\w*)\b",
  caseSensitive: false,
);

/// Someone fell down.
final _down = RegExp(
  r'倒れ|\b(collaps\w*|slumped|keeled|(on|to) the (floor|ground)|fell (down|over))\b',
  caseSensitive: false,
);

/// Whether the AI should read how to check the breathing and do chest
/// compressions ([cprNeed]).
enum CprNeed {
  yes,
  no,

  /// The words do not say whether the person is awake now.
  unclear,
}

/// Whether someone needs the pages on CPR. [questionTexts] is the question as
/// typed and, if there is one, its translation, [alerts] are the lines that
/// show.
///
/// Only with the line on 119 and an AED. It also shows for some people who
/// are awake, and the AI then told a man with rice cake in his throat to get
/// compressions. The line itself always stays, and it says to call 119.
///
/// To leave the pages out by mistake is worse than to show them, so only two
/// things do that: a clear sign that the person is awake now, and a question
/// that names no person who might not respond (an animal, a machine, a fallen
/// thing, "I can't move my leg"). Anything weaker ("was eating", a throat, a
/// dog beside grandpa) makes it unclear at most.
///
/// Unclear when nothing says that someone does not respond *now*: "he
/// collapsed", or "he's waving at us, was lifeless when they got him". People
/// say that someone is awake in too many ways for a list of words, and asked
/// whether the person is awake, Gemma 4 E2B took 13 of 35 emergencies for
/// awake. The AI then gets the pages on checking the response and the
/// breathing, not the one on how to do compressions, and is asked to write
/// about both cases ([speakOfBothCases]).
CprNeed cprNeed(List<String> questionTexts, List<Alert> alerts) {
  if (!alerts.any((l) => l.id == noResponseLine)) return CprNeed.no;
  final texts = [for (final t in questionTexts) t.replaceAll('’', "'")];
  final state = texts.map(_stateIn).nonNulls.firstOrNull;
  if (state == _State.awake) return CprNeed.no;
  final out = texts.any(_out.hasMatch);
  final person = texts.any(_person.hasMatch);
  final choking = texts.any(_choking.hasMatch);
  final machine = texts.any(_machine.hasMatch);
  if (texts.any(_unborn.hasMatch) && !_outBesides(texts, _onlyNotMoving) ||
      !out && texts.any(_confused.hasMatch) && !texts.any(_down.hasMatch)) {
    return CprNeed.no;
  }
  if (!person && !texts.any(_pronoun.hasMatch)) {
    if (texts.any(_pet.hasMatch)) return CprNeed.no;
    if (machine && !_outBesides(texts, _onlyNotMoving)) return CprNeed.no;
    if (!out && texts.any(_notLyingThere.hasMatch)) return CprNeed.no;
  }
  if (choking && !out && !texts.any(_down.hasMatch)) return CprNeed.no;
  final sure =
      state == _State.out &&
      (person || !texts.any(_pet.hasMatch)) &&
      (!choking ||
          texts.any(_down.hasMatch) ||
          _outBesides(texts, _onlyNoBreath)) &&
      texts.any((t) => _out.allMatches(t).any((m) => !_past(t, m)));
  return sure ? CprNeed.yes : CprNeed.unclear;
}

bool _outBesides(List<String> texts, RegExp weak) =>
    texts.any((t) => _out.allMatches(t).any((m) => !weak.hasMatch(m[0]!)));

/// Words around [_out] that put it in the past.
final _pastForm = RegExp(
  r"^(couldn't|couldnt|wasn't|wasnt|fainted|passed out|blacked out|"
  r'lost consciousness)',
  caseSensitive: false,
);

/// Forms that never speak of the past, also with "this morning" or 「さっき」.
final _presentForm = RegExp(
  r"(ない|無い|ません|ひん|へん)$|^(won't|wont|can't|cant|cannot|isn't|isnt|"
  r"doesn't|doesnt|don't|dont)\b",
  caseSensitive: false,
);
final _pastBefore = RegExp(
  r"\b(was|were|(?<!\b(has|have|hes|shes|he's|she's) )been|got|went|had|had gone|wasn't|wasnt) ((not|totally|completely|"
  r'fully|already|just) )?$',
  caseSensitive: false,
);
final _pastAfter = RegExp('^(かった|でした|だった|した|て(い)?た|った|ってた|してた)');
final _earlier = RegExp(
  r'さっき(?!まで)|最初|昨日|昨夜|今朝|\b(earlier|ago|before|at first|yesterday|'
  r'this morning|after being|last (night|time))',
  caseSensitive: false,
);

/// "Stopped breathing for 10 seconds" is over, "not breathing for 2 minutes"
/// is not.
final _stoppedFor = RegExp(
  r'^stopped .* for (a|like|about|around|[0-9]+) ',
  caseSensitive: false,
);
final _clauseEnd = RegExp(r'[.,!?。、！？\n]|\b(but|now|and)\b|けど|今');

/// Said of the past: "was unconscious", "I couldn't wake him", "stopped
/// breathing for a bit", 「意識がなかった」.
bool _past(String text, RegExpMatch out) {
  if (_presentForm.hasMatch(out[0]!) &&
      !_pastAfter.hasMatch(text.substring(out.end))) {
    return false;
  }
  final before = text.substring(0, out.start).split(_clauseEnd).last;
  final after = text.substring(out.end);
  return _pastForm.hasMatch(out[0]!) ||
      _pastBefore.hasMatch(before) ||
      _pastAfter.hasMatch(after) ||
      _stoppedFor.hasMatch('${out[0]}$after') ||
      _earlier.hasMatch('$before ${after.split(_clauseEnd).first}');
}

enum _State {
  awake,
  out,

  /// Only [_maybeAwake].
  maybe,

  /// Says that they do not respond, and after that something that sounds
  /// awake. Often that is about someone else ("not breathing, please tell me
  /// she is okay"), so it must not count as awake.
  both,
}

/// What [text] says about the person now; null when it says nothing.
///
/// What is said of the past does not count when there is a sign that they are
/// awake: "awake now, but he was unconscious 5 minutes ago". When it says
/// that they do not respond now, a sign before that is over ("he was awake,
/// now he doesn't respond") and one after it leaves it open ([_State.both]).
/// A sign before a fall or faint is over too, unless that was earlier: "she
/// woke up fine, then collapsed", but "talking now, he collapsed an hour ago".
_State? _stateIn(String text) {
  final out = _out.allMatches(text).toList();
  final awake = _awake
      .allMatches(text)
      .where((m) => _saidOfPerson(text, m, out))
      .lastOrNull
      ?.start;
  final now = out.where((m) => !_past(text, m)).lastOrNull?.start;
  if (awake != null) {
    if (now != null) return awake > now ? _State.both : _State.out;
    final later = [
      ...out,
      ..._down.allMatches(text),
    ].where((m) => m.start > awake && !_before(text, m));
    return later.isEmpty ? _State.awake : _State.maybe;
  }
  if (now == null && _maybeAwake.hasMatch(text)) return _State.maybe;
  return out.isEmpty ? null : _State.out;
}

/// Whether the text says that [event] was earlier: "was unconscious", "an hour
/// ago", 「さっき倒れた」. Not "passed out" alone.
bool _before(String text, RegExpMatch event) {
  final before = text.substring(0, event.start).split(_clauseEnd).last;
  final after = text.substring(event.end).split(_clauseEnd).first;
  if (_suddenly.hasMatch(before)) return false;
  return _pastBefore.hasMatch(before) ||
      _wasBefore.hasMatch('$before ${event[0]}$after');
}

final _suddenly = RegExp(r'急に|突然|直後|\bsuddenly\b', caseSensitive: false);
final _wasBefore = RegExp(
  r"さっき|先ほど|最初|昨日|昨夜|今朝|前(に|は)|\b(earlier|ago|before|at first|"
  r"yesterday|this morning|after being|when (we|i|they)|was|were|wasn't|wasnt|"
  r"couldn't|couldnt|had)\b",
  caseSensitive: false,
);

/// Whether the sign [awake] in [text] is said of the person, and as a fact.
/// Not "not breathing or crying", "I am crying", "mom is crying", "I don't
/// know if he is awake", 「意識があるかわからない」.
bool _saidOfPerson(String text, RegExpMatch awake, List<RegExpMatch> out) {
  if (out.any((m) => m.start < awake.end && awake.start < m.end)) return false;
  if (_asked.hasMatch(text.substring(awake.end))) return false;
  final before = text.substring(0, awake.start);
  if (_notAFact.hasMatch(before.split(RegExp(r'[.,!?。、！？\n]')).last)) {
    return false;
  }
  final other = _bystander.firstMatch(before);
  if (other == null) return true;
  // Someone named before is the person the question is about.
  final name = other.namedGroup('kin') ?? other.namedGroup('kin2');
  return name != null &&
      before
          .substring(0, other.start)
          .toLowerCase()
          .contains(name.toLowerCase());
}

final _asked = RegExp('^(の)?(か(?!ら)|かどうか)');
final _notAFact = RegExp(
  r'\b(or|nor) $|\b(if|whether|hope|pray|hoping|tell me)\b|'
  r'\b(that|this|it|what)( is)? $',
  caseSensitive: false,
);
final _bystander = RegExp(
  r"\b(i|i'm|im|we|we're|nobody|no one|everyone|everybody|people|"
  r'(?<kin>mom|mum|mother|dad|father|wife|husband|sister|brother|grandma|'
  r'grandpa|friend|son|daughter))( (is|am|are|was|just|now|still|all|have))* $|'
  '(私|僕|俺|自分|誰も?|みんな|周り|(?<kin2>母|父|妻|夫|姉|妹|兄|弟|祖母|祖父|友達|娘|息子))'
  r'(が|は|も)[^。、\s]{0,2}$',
  caseSensitive: false,
);

/// People in the question, to choose between the pages on chest compressions.
final _people = RegExp(
  '(?<child>赤ちゃん|赤ん坊|あかちゃん|ベビー|乳児|幼児|小児|新生児|生後|子ども(?!会)|子供(?!会)|こども(?!会)|'
  '息子|娘|孫|姪|甥|小学生|園児|児童|幼稚園|保育園|未就学|の子(?![一-龥])|'
  '(?<![0-9０-９一二三四五六七八九十])(1[0-5]|[0-9]|１[０-５]|[０-９]|十[一二三四五]?|[一二三四五六七八九]) ?(歳|才|さい)(?!前)|'
  '[0-9０-９一二三四五六七八九十]{1,3} ?(か月|ヶ月|カ月|ヵ月)(?!前)|'
  r"\b(bab(y|ies)|infants?|newborn|toddlers?|preschooler|child(ren)?|kids?|son(?!'s)|"
  r"daughter(?!'s)|grandson|granddaughter|grandchild|niece|nephew|(?<!oh )boy|girl|"
  r'little (one|brother|sister)|aged? (1[0-5]|[0-9])|'
  r"(he|she|who)('s| is|s) (only |just )?(1[0-5]|[0-9])(?! ?(min|h|day|feet|m\b|times|%|[0-9]))|"
  r'([0-9]{1,3}|one|two|three|four|five|six|seven|eight|nine|ten)[ -]?(month|week|day)s?[ -]?old|'
  r'((?<![0-9])(1[0-5]|[0-9])|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)'
  r'[ -]?(y(ea)?rs?[ -]?old|y ?/? ?o))\b)|'
  '(?<adult>父|母(?!乳)|夫|妻|主人|旦那|嫁|祖父|祖母|じい|ばあ|おじ|おば|おっさん|おっちゃん|'
  '兄|姉|上司|課長|社長|会長|先生|同僚|男性|女性|老人|高齢|大人|'
  r'\b(dad|father|mom|mum|mother|husband|wife|grand(ma|pa|dad|mother|father)|'
  r'uncle|aunt|boss|man|woman|guy|adult|landlord|colleague|neighbou?r|teacher)\b)',
  caseSensitive: false,
);

/// The age of a grown-up, but not of the person who asks.
final _adultAge = RegExp(
  r"(?<!(私|俺|僕|自分)は?)(?<!\b(i'm|im|i am) )("
  '(1[6-9]|[2-9][0-9]|１[６-９]|[２-９][０-９]|[二三四五六七八九]十[一-九]?) ?(歳|才)|'
  r'\b(1[6-9]|[2-9][0-9])[ -]?(y(ea)?rs?[ -]?old|y ?/? ?o)\b)',
  caseSensitive: false,
);

/// A son of 45 is an adult, a baby never.
final _maybeGrown = RegExp(
  '^(息子|娘|孫|姪|甥|son|daughter|grandson|granddaughter|grandchild|niece|nephew|boy|girl)',
  caseSensitive: false,
);

/// Whether the person who does not respond is a child: the one named last
/// before the text says so, or the next one. "My husband is not breathing,
/// the kids are here" is about an adult. Null when it names nobody.
bool? _isChild(String text) {
  final grown = _adultAge.hasMatch(text);
  final people = _people.allMatches(text).toList();
  if (people.isEmpty) return grown ? false : null;
  final out = _out.allMatches(text).toList();
  final sign = out.where((m) => !_past(text, m)).firstOrNull ?? out.firstOrNull;
  final before = sign == null
      ? null
      : people.where((m) => m.start < sign.start).lastOrNull;
  final person = before ?? people.first;
  return person.namedGroup('child') != null &&
      !(grown && _maybeGrown.hasMatch(person[0]!));
}

final _breathing = RegExp('呼吸の確認');
final _adult = RegExp('胸骨圧迫.*やり方');
final _young = RegExp('(子ども|小児).*胸骨圧迫');

/// The pages for someone who does not respond, from the source that the 119
/// line in [alerts] comes from: to call 119, to check the breathing, and how
/// to do chest compressions, for a child ([questionTexts]) those for
/// children: 5 cm deep is wrong for a baby.
///
/// With another safety line only the first two (for a child all three), the second of which says to
/// start compressions: digging out, fresh air or keeping warm must not be
/// lost in an answer of three sentences. The same when it is [CprNeed.unclear]
/// whether the person is awake.
List<Passage> cprPages(
  KnowledgePackage package,
  List<String> questionTexts,
  List<Alert> alerts,
) {
  final need = cprNeed(questionTexts, alerts);
  if (need == CprNeed.no) return const [];
  final line = alerts.where((l) => l.id == noResponseLine).firstOrNull;
  final own = line == null ? null : package.passageOf(line);
  if (own == null) return const [];
  final source = package.passages.where((p) => identical(p.source, own.source));
  Passage? page(RegExp heading) =>
      source.where((p) => heading.hasMatch(p.heading)).firstOrNull;
  final child =
      [for (final t in questionTexts) t.replaceAll('’', "'")]
          .map(_isChild)
          .nonNulls
          .firstOrNull ??
      false;
  return [
    own,
    ?page(_breathing),
    if (need == CprNeed.yes && (alerts.length == 1 || child))
      ?page(child ? _young : _adult),
  ];
}

/// Whether the answer should speak of both cases, awake or not
/// ([CprNeed.unclear]). Not for a general question (「AEDの使い方」), nor with
/// another safety line: two sentences on this would leave none for digging
/// out, fresh air or warmth.
bool speakOfBothCases(List<String> questionTexts, List<Alert> alerts) =>
    alerts.length == 1 &&
    cprNeed(questionTexts, alerts) == CprNeed.unclear &&
    questionTexts.any(
      (t) =>
          _out.hasMatch(t) ||
          _down.hasMatch(t) ||
          _drowned.hasMatch(t) ||
          _maybeAwake.hasMatch(t),
    );

final _drowned = RegExp('溺れ|おぼれ|drown', caseSensitive: false);
