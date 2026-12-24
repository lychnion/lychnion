// Reads "how much water for 4 people for 3 days?" by allow-lists. Every
// word must be one the app knows: one word left over (a baby, a
// grandmother, three groups, washing, a wound) can change the amount. And
// the question must ask for an amount: "Can we drink the water? We are 4"
// holds only known words too. When in doubt nothing is read: the answer is
// then the AI's, as for any other question.

import 'plain_numbers.dart';

/// A longer question holds more than one plain question.
const maxWaterQuestion = 200;

/// More people or days than this is no household or shelter question.
const _maxPeople = 1000, _maxDays = 31;

/// The people and days [question] names, when it asks for an amount of
/// drinking water for them and says nothing else. Days are null when it
/// names none (or asks per day); null when the question is anything else.
///
/// It is either only a bare phrase ("water for 4 people for 3 days", no
/// verb), or has one sentence that asks how much water ([_asks]). Sentences
/// next to that one may only say who, how long and why ("We are 4."), or
/// be polite.
({int people, int? days})? readWaterQuestion(String question) {
  if (question.length > maxWaterQuestion) return null;
  final sentences = [
    for (final m in _sentence.allMatches(plainText(question)))
      if (m[1]!.trim().isNotEmpty) (text: m[1]!, end: m[2]!),
  ];
  final asking = sentences.where((s) => _asks.hasMatch(s.text)).length;
  if (asking > 1) return null;
  if (asking == 1) sentences.removeWhere((s) => _polite.hasMatch(s.text));
  final wanted = sentences.any((s) => _wantsWater.hasMatch(s.text));
  final shelter = sentences.any((s) => _place.hasMatch(s.text));
  final read = _Read();
  for (final s in sentences) {
    final asks = _asks.hasMatch(s.text);
    // "We are 4? How much water?": a second question.
    if (!asks && asking == 1 && s.end.contains('?')) return null;
    final known = asks
        ? _inAsking
        : asking == 1
        ? _inContext
        : _inPhrase;
    if (!read.all(s.text, known)) return null;
    // "How long do we stay? 4 people, water": how much of what?
    if (asks && !wanted && !_water.hasMatch(s.text)) return null;
    if (asks && _otherSubject.hasMatch(s.text)) return null;
    // "The water stored at the shelter": what is there, not what is needed.
    if (asks && shelter && !_needed.hasMatch(s.text)) return null;
  }
  final _Read(:people, :days, :water, :perDay) = read;
  if (!water || people == null || (perDay && days != null)) return null;
  if (people < 1 || people > _maxPeople) return null;
  if (days != null && (days < 1 || days > _maxDays)) return null;
  return (people: people, days: days);
}

class _Read {
  int? people, days;
  var water = false, perDay = false;

  /// Reads [s] from start to end; false when a piece is not [known], or a
  /// second number of people or days comes (which one counts is a guess).
  bool all(String s, RegExp known) {
    for (var at = 0; at < s.length;) {
      final m = known.matchAsPrefix(s, at) as RegExpMatch?;
      if (m == null || m.end == at) return false;
      at = m.end;
      // Not every kind of sentence has every group.
      String? named(String g) =>
          m.groupNames.contains(g) ? m.namedGroup(g) : null;
      String? first(List<String> groups) =>
          groups.map(named).nonNulls.firstOrNull;
      water = water || named('water') != null;
      perDay = perDay || named('perDay') != null;
      if (first(const ['pJa', 'pEn', 'pOf', 'pWe', 'pFor', 'alone'])
          case final n?) {
        if (people != null) return false;
        people = named('alone') != null ? 1 : wholeNumber(n);
        if (people == null) return false;
      } else if (first(const ['dJa', 'dEn']) case final n?) {
        final count = n == 'a' ? 1 : wholeNumber(n);
        if (days != null || count == null) return false;
        final hours = count % 24 == 0 ? count ~/ 24 : null;
        days = switch (first(const ['uJa', 'uEn'])) {
          '週間' || 'week' => count * 7,
          '時間' || 'hour' => hours,
          _ => count,
        };
        // 36 hours: no whole days.
        if (days == null) return false;
      }
    }
    return true;
  }
}

/// A sentence and its end. A dot before a digit is part of a number (1.5
/// days, .5 days), which nothing below takes.
final _sentence = RegExp(r'((?:[^。!?;.\n]|\.(?=\d))+)([。!?;.\n]*)');

const _kind = '(?:drinking |emergency |bottled )?';
const _size =
    r'\d{1,2}(?:\.\d)?\s?(?:リットル|l)の?(?=ペットボトル|ボトル)|'
    r'(?:\d{1,2}(?:\.\d)?|one|two)[\s-]?(?:l|lit(?:re|er)s?)[\s-](?=(?:water )?bottles?\b)';

const _howMuchJa =
    '(?:どれ(?:くらい|ぐらい|だけ|ほど)|どんくらい|どの(?:くらい|ぐらい|程度)|何(?:リットル|l|本)分?(?:くらい|ぐらい|ほど)?)';

/// What asks for an amount of water, and nothing else: not "how long",
/// "how many days", いくら (a price), "how much is" (a price), 何日分.
final _asks = RegExp(
  '$_howMuchJa|'
  // 量は？, 目安を教えて; not 量は必要ですか.
  '(?:量|目安)(?=は?[\\s、]*\$|[はを]?(?:教えて|知りたい))|'
  '\\bhow much ${_kind}water\\b|'
  '\\bhow many (?:$_size)?(?:lit(?:re|er)s|gallons|bottles|${_kind}water bottles)\\b|'
  r"\bwhat(?: is the|'s the)?(?: recommended| right| minimum| required| total)?"
  r' (?:amount|quantity) of\b',
);

/// 断水 is a cut-off, not water.
final _water = RegExp('(?<!断)水|water');

/// "We want to store water. How much for 4?"
final _wantsWater = RegExp('(?<!断)水を.*(?:備蓄|用意|準備)したい');

/// どれくらい of something else: 断水はどれくらい.
final _otherSubject = RegExp(
  '(?:断水|停電|地震|災害|避難所|避難生活|自宅)(?:は|が|って)?\\s?$_howMuchJa(?!の?水)',
);

/// Where water may be in stock already.
final _place = RegExp('避難所|職場|会社');

final _needed = RegExp('必要|要[りる]|い[るり]');

/// A sentence that only is polite.
final _polite = RegExp(
  r'^[\s、,]*(?:どうか|どうぞ|よろしく|please)?[\s、,]*'
  '(?:$_tellMe|お願い(?:します|いたします|致します)|'
  'ありがとう(?:ございます)?|すみません(?:が)?|すいません|こんにちは|こんばんは|'
  r"thanks(?: a lot| in advance)?|thank you(?: very much| in advance)?|"
  r'(?:can you |could you )?(?:please )?(?:tell me|let me know|help)|please|'
  r'hello|hi|excuse me)[\s、,]*$',
);

const _tellMe =
    '教えて(?:ください|下さい|いただけますか|いただけませんか|もらえますか|'
    'もらえませんか|ほしいです|欲しいです|ほしい|くれますか|くれる|ね)?';

/// Who, how long, and water: in every kind of sentence.
final _basics = [
  r'\s+|[、,:・]',
  '(?:お)?(?<pJa>$jaNumber)\\s?[人名](?:家族|世帯|暮らし|分)?',
  '(?<pEn>$enNumber)[\\s-]?(?:people|persons?|adults?|family members|of us)\\b',
  '(?:family|household) of (?<pOf>$enNumber)(?:\\s(?:people|persons|adults))?\\b',
  // "1日(に)": per day. "7日は", "7日に", "7日の地震": a date.
  '(?<perDay>[1一]日(?![間分はがも])(?:あたり|当たり|に)?|'
      r'(?:per|a|each|every) day\b|daily\b)',
  '(?<dJa>$jaNumber)\\s?(?<uJa>週間|時間(?!\\s?[はにがも])|日(?=[間分])|日(?!\\s?[はにがも]|[の、\\s]{0,2}(?:大?地震|災害)))'
      '間?分?(?:続(?:いています|いている|いたら|いた|いて|く))?',
  '(?<dEn>$enNumber|a)[\\s-]?(?<uEn>day|week|hour)s?(?:\'s?)?\\b',
  '(?<water>飲料水|飲み水|飲用水|飲む水|お水|水|${_kind}water\\b)',
  _anyOf('家族|世帯|大人|成人|我が家|わが家|非常用|災害用|備蓄用|防災用|緊急用|備蓄|の'),
  '(?<=[人名族帯らし日分間])で(?!す|しょう)',
  '(?:${_anyOf('for|of|the|a|an|my|our|family|household|storage|supply')})\\b',
];

/// "4人で3日分の水は？", "water for 4 people for 3 days": nothing that makes
/// it a sentence of its own. は only at the end: 水は非常用 asks something.
final _inPhrase = _oneOf([
  ..._basics,
  r'は(?=[\s、]*$)',
  '(?:震度[0-7][強弱]?の)?(?:大?地震|災害|停電|断水)に備えて',
  r'(?:amount|quantity|lit(?:re|er)s) of\b|needed(?= for\b)',
]);

/// Next to the sentence that asks: who, how long and why. No other verb.
final _context = [
  // Before the basics: "the water is off" starts like "the water".
  "(?:we are|we're|there are) (?<pWe>$enNumber)"
      r'(?=\s*(?:,|$)| in total\b| at home\b)',
  r"(?:i have|we have|i've got|we've got|got)(?= an? (?:family|household) of\b)",
  "(?:i have|we have|i've got|we've got|got)(?= $enNumber people\\b)",
  r'(?<=people )here\b',
  '(?:my|our) (?:family|household) has(?= $enNumber (?:people|persons|members)\\b)',
  r'(?<=people )in (?:my|our|the) (?:family|household|house|home)\b',
  r"(?<alone>i live alone|(?:i am|i'm) (?:living )?alone|living alone|i live by myself|just me)\b",
  // The water is off: not the water asked for.
  '(?:断水|停電)(?:と(?=断水|停電)|しています|している|中|したら|が続いています|が続いている)?',
  r"(?:the )?(?:tap )?water(?: supply)? (?:has been|is|was) (?:off|cut off)\b",
  r'the (?:power|electricity) (?:has been|is|was) (?:off|out)\b',
  _size,
  '震度[0-7][強弱]?',
  r'(?:in case of|in|during|after|for) (?:an? |the )?'
      r'(?:disaster|emergency|earthquake|power cut|blackout|outage)s?\b',
  '(?<=水)を|(?:備蓄|用意|準備)したい(?=の?です|\\s*\$)',
  ..._basics,
  // Who, and what they do for those days.
  '私たち|私達|わたしたち|うち|夫婦(?=[2二]人)|すみません|すいません|こんにちは',
  '(?<=人)が?います',
  '(?<=[日間])を?(?:過ごします|(?:過ごす|暮らす|生きる|しのぐ)(?:のに|には)?)',
  '(?<=人で)(?:住んで|暮らして)います',
  // 4人×3日分.
  '(?<=[人分])[×x](?=\\d)',
  '避難する(?=とき|時|なら|場合)',
  _anyOf(
    'に備えます|に備えています|に備えて|避難しています|避難します|避難所|職場|会社|避難生活|自宅|マンション|アパート|もし|'
    '災害|大地震|地震|ペットボトル|全員|全部で|合計|です|だと|なら|で|に|は|が',
  ),
  "(?:${_anyOf("we are|we're|i am|i'm|there are|will shelter|are sheltering|"
  'in total|at home|hello|hi|hey')})\\b",
];

final _inContext = _oneOf(_context);

/// Next to "how much": words that ask for what is needed. Not of having,
/// costing, lasting or being allowed: "how much water do we have".
final _inAsking = _oneOf([
  _asks.pattern.replaceAll('${_kind}water', '(?<water>${_kind}water)'),
  // Before the で and に of the context.
  'でしょう(?=か?[ねな\\s、]*\$)|になります(?=か)|になる(?=の?か?[\\s、]*\$|でしょう)|'
      'なん(?:でしょう|だろう)|だろう|だと思います(?=か)',
  'over(?= $enNumber (?:days|weeks)\\b)',
  // "How much water for 4?", "With 4 people, how much ...".
  'for (?<pFor>$enNumber)(?=\\s*(?:,|\$))',
  '^with(?= $enNumber (?:people|adults|of us)\\b)',
  ..._context,
  // "How much water do we have", "do we get at a shelter": not what is
  // needed. After "should" or "to" it is, but "to know how much we have"
  // is not.
  r'(?<=\bwater\b.*\b(?:should|must|to)\b.*)(?:have on hand|have|store|'
      r'stock up on|stock up|stockpile|stock|keep|set aside|get|buy|prepare|drink|bring|pack|be storing|be stored)\b',
  r'have to(?= (?:store|stock|stockpile|keep|get|buy|prepare|bring|pack)\b)',
  r'(?<=\bto )(?:last|survive)\b|at least\b|minimum\b',
  r'will (?=.*\bneed\b)|worth of\b',
  r'(?:can|could|would) you (?:please )?tell me\b|tell me\b|let me know\b',
  r"(?:i would like|i'd like|i want|i need) to know\b|do you know\b",
  r"'s(?= (?:needed|required|recommended)\b)",
  // Not "my family and 4 people".
  r'and(?=\s(?:we need|how much|how many)\b)',
  'and(?= $enNumber (?:days|weeks)\\b)',
  // How much is right, not "is a shelter all right?".
  '(?<=ば|たら|$_howMuchJa[でが]?|(?:分量|量)[でが])(?:いい|よい|良い)(?:ん(?=です))?',
  '(?<=$_howMuchJa(?:が)?)あれば(?:足りますか|足ります|足りる|大丈夫|安心)?',
  '(?<=備蓄|用意|準備)を?(?:したら(?=いい|よい|良い)|するとしたら|するには|するのに)',
  // Of the question itself, at its end: not "do we flee, how much ...".
  '(?<!(?:避難し(?:ます|ています)|断水|停電|地震|災害|避難所|避難生活|自宅|ペットボトル)(?:です|でしょう)?)'
      'か(?=[ねな\\s、]*(?:\$|教えて|知りたい))',
  _tellMe,
  _anyOf(
    '時|とき|場合|ため|ボトル|分量|総量|量|目安|必要|要りますか|要ります|要る|'
    'いりますか|いります|いるの|いる|用意|準備|ストック|'
    'しておけば|しとけば|備えておけば|備えとけば|買っとけば|しておく|すれば|すべき|べき|したい|備えれば|備える|備えたい|備え|'
    '買えば|買う|買っておけば|持っていけば|って|'
    '知りたい|最低限|最低|少なくとも|'
    // Not と, も, や: they add people or things.
    'なの|だったら|を|ね|よ|な',
  ),
  // Not with, plus, other, more, each, me: they add or split people.
  '(?:${_anyOf('do|does|should|must|would|be|is|are|we|you|i|to|if|so|please|need|needs|'
  'needed|required|recommended|require|enough|people|adults|litres|liters|gallons|'
  'bottles')})\\b',
]);

/// Longest first, so that the whole word counts.
String _anyOf(String words) =>
    (words.split('|')..sort((a, b) => b.length.compareTo(a.length))).join('|');

/// One known piece. The order counts: the first that fits.
RegExp _oneOf(List<String> pieces) => RegExp(pieces.join('|'));
