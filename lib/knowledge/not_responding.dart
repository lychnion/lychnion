import 'knowledge_package.dart';
import 'safety_line_ids.dart';

/// Someone does not respond or breathe, as people type it.
///
/// Not 息ができない or "can't breathe", which people who are awake say too.
final _out = RegExp(
  '意識(が|は|も)?(ない|な(?=かった)|無い|なし|無し|なく|無く|ありません|戻らな|不明|失|を失(?!いかけ|いそう)|うしな)|いしき(が)?な|'
  '気(を)?失(?!い(かけ|そう))|(気絶|失神)(?!し(そう|かけ)|から)|無反応|ぴくりとも|ピクリとも|びくとも|動いて(い)?(ない|ません)|反応(が|は|も)?(ない|な(?=かった)|無い|なし|無し|なく|しな|しません|ありません|せん|うす|薄)|(答え|こたえ)(ない|ません)|'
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

/// Sounds as if someone is awake now. It may be about someone else ("I am on
/// the phone", "the kids are crying"), so it only makes the question
/// [CprNeed.unclear].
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

/// Something is stuck in the throat.
final _choking = RegExp(
  '(?<!雪[がで])詰ま|つま(っ|ら|る|り(?=そう|か|ま))|詰め(た|て)|喉|のど(?!ちら|こ|れ|の人)|ノド|誤嚥|窒息|(?<!水)(?<!水を)飲み込ん|'
  r'\b(chok\w*|heimlich|throat|swallowed(?! ([a-z]+ ){0,4}(sea|pool)?water)|gagging|cough(ing)? up)\b',
  caseSensitive: false,
);

/// With [_choking], "not breathing" alone is not sure: people say that of
/// someone who still stands there and needs blows on the back.
final _onlyNoBreath = RegExp(
  '息|呼吸|'
  r"\b((not|isn't|isnt|ain't|aint|stopped|doesn't|doesnt|no) breath\w*)\b",
  caseSensitive: false,
);

/// Someone fell down or into water.
final _down = RegExp(
  '倒れ|くずれ落|崩れ落|溺れ|おぼれ|'
  r'\b(collaps\w*|slumped|keeled|drown\w*|(on|to) the (floor|ground)|fell (down|over))\b',
  caseSensitive: false,
);

/// A thing that fell over, or a dream.
final _thing = RegExp(
  '(テレビ|(?<![一-龥])木|棚|家具|サーバー?|電柱|塀|看板|冷蔵庫|自転車|バイク|テント|タンス|機|ポール|柱|旗)'
  '(が|は|も)?(急に|突然|全部)?倒れ|倒れた(サーバー?|木(?![一-龥])|棚|自転車|テント)|夢(?!中)',
);

/// Someone who cannot move away, or fears to faint.
final _cannotMove = RegExp(
  '動け(ない|ません|なく|ん)|気を失いそう|'
  r"\b(can't|cant|cannot|can not|unable to) (move|walk|get up)\b|"
  r'\b(will|might|may|gonna|going to|about to) (go unconscious|pass out|faint|'
  r'black out)\b',
  caseSensitive: false,
);

/// Confused, but there is an answer: other pages matter more (altitude).
final _confused = RegExp(
  r'もうろう|朦朧|\b(confused|drowsy|delirious)\b',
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

/// An animal that does not breathe or move. The pages are for people. Not a
/// horse or cow: people get hurt by those.
final _pet = RegExp(
  '(犬|猫|ねこ|ネコ|いぬ|ハムスター|うさぎ|ウサギ|インコ|小鳥)(が|は|も)?(急に|突然)?'
  '(息|呼吸|動か|ぐったり|倒れ|反応|起き|溺|おぼれ|意識)|'
  r"\b(dog|cat|puppy|kitten|hamster|rabbit|bird|parrot)('s)? "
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

/// Whether the AI should read how to check the breathing and do chest
/// compressions ([cprNeed]).
enum CprNeed {
  yes,
  no,

  /// The words do not say for sure that the person does not respond now.
  unclear,
}

/// Whether someone needs the pages on CPR. [questionTexts] is the question as
/// typed and, if there is one, its translation, [alerts] are the lines that
/// show.
///
/// Only with the line on 119 and an AED, which itself always stays.
///
/// Words that sound awake never take the pages away. Three versions of a rule
/// that did lost real emergencies: 「電話してる」 (I am on the phone) has
/// 「話してる」 (is talking) in it, "the kids are crying" is not about dad. Nor
/// can the model tell: asked whether the person is awake, Gemma 4 E2B took 13
/// of 35 emergencies for awake. So a question is unclear unless it says that
/// someone does not respond now, and nothing in it sounds awake.
///
/// No pages only when no person who may not respond is meant: a dog, a
/// machine, a fallen tree, an unborn baby, "I can't move my leg", or someone
/// who is confused but has not fallen.
CprNeed cprNeed(List<String> questionTexts, List<Alert> alerts) {
  if (!alerts.any((l) => l.id == noResponseLine)) return CprNeed.no;
  final texts = _plain(questionTexts);
  bool any(RegExp r) => texts.any(r.hasMatch);
  final out = any(_out), down = any(_down), person = any(_person);
  final onlyStill = !_outBesides(texts, _onlyNotMoving);
  if (any(_unborn) && onlyStill && !down) return CprNeed.no;
  if (any(_confused) && !out && !down) return CprNeed.no;
  if (!person && !any(_pronoun)) {
    if (any(_pet)) return CprNeed.no;
    if (any(_machine) && onlyStill && !down) return CprNeed.no;
    if (any(_thing) && !out) return CprNeed.no;
    if (any(_cannotMove) && !out && !down) return CprNeed.no;
  }
  final sure =
      texts.any((t) => _out.allMatches(t).any((m) => !_past(t, m))) &&
      !texts.any(_soundsAwake) &&
      (person || !any(_pet)) &&
      (!any(_choking) || down || _outBesides(texts, _onlyNoBreath));
  return sure ? CprNeed.yes : CprNeed.unclear;
}

/// A question is short; the length only keeps a pasted text from taking long.
List<String> _plain(List<String> texts) => [
  for (final t in texts)
    (t.length > 1000 ? t.substring(0, 1000) : t).replaceAll('’', "'"),
];

bool _outBesides(List<String> texts, RegExp weak) =>
    texts.any((t) => _out.allMatches(t).any((m) => !weak.hasMatch(m[0]!)));

/// Whether [text] sounds awake after the last thing it says about not
/// responding now. Before that it is over: "he was talking, now he doesn't
/// respond". Not "not conscious", which is a word for both.
bool _soundsAwake(String text) {
  final out = _out.allMatches(text).toList();
  final now = out.where((m) => !_past(text, m)).lastOrNull;
  return _awake
      .allMatches(text)
      .any(
        (a) =>
            (now == null || a.start > now.start) &&
            !out.any((m) => m.start < a.end && a.start < m.end),
      );
}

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

/// A child: the page for children says how deep for a small chest.
///
/// Not "my son's teacher", 「息子の野球の試合で」, "oh boy".
const _childWords =
    '赤ちゃん|赤ん坊|あかちゃん|赤子|ベビー|乳児|幼児|小児|新生児|男児|女児|坊や|子ども(?!会)|子供(?!会)|こども(?!会)|'
    'お子さん|ちび|チビ|息子|娘|次男|長男|三男|次女|長女|三女|末っ子|孫|姪|甥|小学生|園児|児童|未就学児|'
    '(?<![一-龥])子(?![一-龥ど])';
const _childWordsEn =
    r"(bab(y|ies)|infant|newborn|toddler|preschooler|kindergart[a-z]+|child|kid|kiddo|son|daughter|"
    r'grandson|granddaughter|grandchild|niece|nephew|(?<!oh )boy|girl|little one)';
final _child = RegExp(
  '($_childWords)(?!の(?!息|呼吸|意識|反応|様子|脈|心臓|口))|'
  '(?<![0-9０-９一二三四五六七八九十])(1[0-2]|[0-9]|１[０-２]|[０-９]|十[一二]?|[一二三四五六七八九]) ?(歳|才|さい)(?!前)|'
  '生後|[0-9０-９一二三四五六七八九十]{1,3} ?(か月|ヶ月|カ月|ヵ月)の|'
  '\\b$_childWordsEn(ren|s)?\\b(?!\'s)|'
  r"\baged? (1[0-2]|[0-9])\b|"
  r"\b(he|she|who)('s| is|s) (only |just )?(1[0-2]|[0-9]|two|three|four|five|six|seven)(?=$|[.,!?]| and\b| years?\b)|"
  r'\b([0-9]{1,2}|one|two|three|four|five|six|seven|eight|nine|ten)[ -]?(month|week|day)s?[ -]old\b|'
  r'(?<![0-9])\b(1[0-2]|[0-9]|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)'
  r'[ -]?(y(ea)?rs?[ -]?old|y ?/? ?o)\b',
  caseSensitive: false,
);

const _adultWords =
    '父|母(?!乳)|夫|妻|主人|旦那|祖父|祖母|じいちゃん|じいさん|ばあちゃん|ばあさん|おじさん|おばさん|'
    'おっさん|おっちゃん|上司|課長|部長|社長|会長|先生|同僚|コーチ|運転手|男性|女性|老人|お年寄り|高齢者|大人|パパ|ママ';
const _adultWordsEn =
    r'(dad|daddy|father|mom|mum|mother|husband|wife|grandma|grandpa|granddad|grandad|grandmother|'
    r'grandfather|nan|uncle|aunt|boss|man|woman|landlord|colleague|coworker|coach|teacher|driver)';
const _adultAge =
    '(1[89]|[2-9][0-9]|１[８９]|[２-９][０-９]|[二三四五六七八九]十[一-九]?) ?(歳|才)';
const _adultAgeEn = r'(1[89]|[2-9][0-9])[ -]?(y(ea)?rs?[ -]?old|y ?/? ?o)';

/// Any grown-up, also one who only stands there.
final _adult = RegExp(
  '$_adultWords|$_adultAge|\\b($_adultWordsEn|$_adultAgeEn)\\b',
  caseSensitive: false,
);

/// A grown-up who is said not to respond, right before [_out]: 「父が息」,
/// "my 80 year old dad is not".
final _adultSubject = RegExp(
  '($_adultWords)(さん)?(が|は|も|の)?[ 、　]?(急に|突然|もう|今|全然)?'
  '((倒れて|溺れて|おぼれて)[ 、　]?(呼んでも|声をかけても|揺すっても|ゆすっても)?)?\$|'
  r"(^|[.,!?;:\n]|\b(and|but|says|help))\s*((my|our|the|an?|this|some)\s+)?"
  '($_adultAgeEn\\s+|(old|elderly|older)\\s+)*$_adultWordsEn'
  r"\s+((is|has|was|just|suddenly|now|completely|totally|collapsed|fell|and)\s+)*$",
  caseSensitive: false,
);

/// Whether the person who does not respond is a child (true) or a grown-up
/// (false), so that the AI may read how to do the compressions. Null unless
/// that is clear: 5 cm deep is wrong for a baby. The page on the breathing
/// says to start compressions in any case.
bool? _isChild(String text) {
  final out = _out.allMatches(text).where((m) => !_past(text, m));
  if (out.any((m) => _adultSubject.hasMatch(text.substring(0, m.start)))) {
    return false;
  }
  return _child.hasMatch(text) && !_adult.hasMatch(text) ? true : null;
}

final _breathing = RegExp('呼吸の確認');
final _adultPage = RegExp('胸骨圧迫.*やり方');
final _childPage = RegExp('(子ども|小児).*胸骨圧迫');

/// The pages for someone who does not respond, from the source that the 119
/// line in [alerts] comes from: to call 119, to check the breathing, and,
/// when [cprNeed] is sure and it is clear whether an adult or a child is
/// meant, how to do chest compressions.
///
/// With another safety line an adult gets only the first two, the second of
/// which says to start compressions: digging out, fresh air or keeping warm
/// must not be lost in an answer of three sentences.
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
  // The question and its translation must not disagree.
  final kinds = _plain(questionTexts).map(_isChild).nonNulls.toSet();
  final child = kinds.length == 1 ? kinds.single : null;
  return [
    own,
    ?page(_breathing),
    if (need == CprNeed.yes && child == true) ?page(_childPage),
    if (need == CprNeed.yes && child == false && alerts.length == 1)
      ?page(_adultPage),
  ];
}

/// Whether the answer should speak of both cases, awake or not
/// ([CprNeed.unclear]). Not for a general question (「AEDの使い方」), nor with
/// another safety line: two sentences on this would leave none for digging
/// out, fresh air or warmth.
bool speakOfBothCases(List<String> questionTexts, List<Alert> alerts) =>
    alerts.length == 1 &&
    cprNeed(questionTexts, alerts) == CprNeed.unclear &&
    _plain(questionTexts).any(
      (t) =>
          _out.hasMatch(t) ||
          _down.hasMatch(t) ||
          _awake.hasMatch(t) ||
          _choking.hasMatch(t),
    );
