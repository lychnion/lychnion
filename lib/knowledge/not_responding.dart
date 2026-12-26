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
/// the phone", "the kids are crying"), so it only leads to
/// an answer for both cases.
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

/// A machine that does not move, which [_out] would take for a person.
final _machine = RegExp(
  '(発電機|エンジン|車|スマホ|テレビ|パソコン|機械|ストーブ|エアコン)(が|は|も)?(急に|全然|まったく)?'
  '(動か|止ま)|'
  r'(?<!\bin (the|a|my|his|her|our) )\b(generator|engine|car|phone|tv|computer|heater|machine) '
  r"((is|has|just|suddenly) )?(not|isn't|isnt|won't|wont|stopped|doesn't)\b",
  caseSensitive: false,
);

/// Not a horse or cow: people get hurt by those.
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

/// Whether a question ([questionTexts]: as typed and, if there is one, its
/// translation) says that someone does not respond now, and nothing in it
/// sounds awake.
///
/// This only decides whether the answer should speak of both cases. It must
/// never decide which pages the AI reads: five versions of a rule that did
/// lost real emergencies, or gave a child the page for adults. 「電話してる」
/// (I am on the phone) has 「話してる」 (is talking) in it, "the kids are
/// crying" is not about dad, 「大丈夫」 has 「夫」 (husband) in it.
bool surelyNotResponding(List<String> questionTexts) {
  final texts = _plain(questionTexts);
  bool any(RegExp r) => texts.any(r.hasMatch);
  return texts.any((t) => _out.allMatches(t).any((m) => !_past(t, m))) &&
      !texts.any(_soundsAwake) &&
      (!any(_choking) || any(_down) || _outBesides(texts, _onlyNoBreath));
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

final _breathing = RegExp('呼吸の確認');

/// The pages the AI reads whenever the line on 119 and an AED shows, from the
/// source that line in [alerts] comes from: to call 119, and to check the
/// breathing, which says when to start chest compressions.
///
/// No page on how to do them: 5 cm deep is wrong for a baby, and a question
/// does not always say who it is about.
List<Passage> cprPages(KnowledgePackage package, List<Alert> alerts) {
  final line = alerts.where((l) => l.id == noResponseLine).firstOrNull;
  final own = line == null ? null : package.passageOf(line);
  if (own == null) return const [];
  return [
    own,
    ...package.passages
        .where(
          (p) =>
              identical(p.source, own.source) && _breathing.hasMatch(p.heading),
        )
        .take(1),
  ];
}

/// Whether the answer should speak of both cases, awake or not: when a
/// question is about someone and not [surelyNotResponding]. Not for a general
/// question (「AEDの使い方」), an animal or a fallen tree, nor with another
/// safety line: two sentences on this would leave none for digging out, fresh
/// air or warmth.
bool speakOfBothCases(List<String> questionTexts, List<Alert> alerts) {
  if (alerts.length != 1 || alerts.single.id != noResponseLine) return false;
  final texts = _plain(questionTexts);
  bool any(RegExp r) => texts.any(r.hasMatch);
  final someone = any(_person) || any(_pronoun);
  return !surelyNotResponding(questionTexts) &&
      (someone || !any(_pet) && !any(_machine) && !any(_thing)) &&
      (any(_out) || any(_down) || any(_awake) || any(_choking));
}
