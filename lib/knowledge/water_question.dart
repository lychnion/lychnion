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
/// next to that one may only say who, how long and why ("We are 4.").
({int people, int? days})? readWaterQuestion(String question) {
  if (question.length > maxWaterQuestion) return null;
  final sentences = [
    for (final m in _sentence.allMatches(plainText(question)))
      if (m[1]!.trim().isNotEmpty) (text: m[1]!, end: m[2]!),
  ];
  final asking = sentences.where((s) => _asks.hasMatch(s.text)).length;
  if (asking > 1) return null;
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
    if (asks && !_water.hasMatch(s.text)) return null;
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
      if (first(const ['pJa', 'pEn', 'pOf', 'pWe', 'alone']) case final n?) {
        if (people != null) return false;
        people = named('alone') != null ? 1 : wholeNumber(n);
        if (people == null) return false;
      } else if (first(const ['dJa', 'dEn']) case final n?) {
        final count = n == 'a' ? 1 : wholeNumber(n);
        if (days != null || count == null) return false;
        final unit = first(const ['uJa', 'uEn']);
        days = unit == '週間' || unit == 'week' ? count * 7 : count;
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
    r'(?:\d{1,2}(?:\.\d)?|one|two)[\s-]?(?:l|lit(?:re|er)s?)[\s-](?=bottles?\b)';

const _howMuchJa = '(?:どれ(?:くらい|ぐらい|だけ|ほど)|どの(?:くらい|ぐらい)|何(?:リットル|l|本))';

/// What asks for an amount of water, and nothing else: not "how long",
/// "how many days", いくら (a price), "how much is" (a price), 何日分.
final _asks = RegExp(
  '$_howMuchJa|'
  // 量は？, 目安を教えて; not 量は必要ですか.
  '(?:量|目安)(?=は?[\\s、]*\$|[はを]?(?:教えて|知りたい))|'
  '\\bhow much ${_kind}water\\b|'
  '\\bhow many (?:$_size)?(?:lit(?:re|er)s|bottles)\\b|'
  r'\bwhat (?:is the )?(?:amount|quantity) of\b',
);

final _water = RegExp('水|water');

/// Who, how long, and water: in every kind of sentence.
final _basics = [
  r'\s+|[、,:・]',
  '(?:お)?(?<pJa>$jaNumber)\\s?[人名](?:家族|世帯|暮らし|分)?',
  '(?<pEn>$enNumber)[\\s-]?(?:people|persons?|adults?|family members|of us)\\b',
  '(?:family|household) of (?<pOf>$enNumber)(?:\\s(?:people|persons|adults))?\\b',
  // "1日(に)": per day. "7日は", "7日に", "7日の地震": a date.
  '(?<perDay>[1一]日(?![間分はがも])(?:あたり|当たり|に)?|'
      r'(?:per|a|each|every) day\b|daily\b)',
  '(?<dJa>$jaNumber)\\s?(?<uJa>週間|日(?=[間分])|日(?!\\s?[はにがも]|[の、\\s]{0,2}(?:大?地震|災害)))'
      '間?分?(?:続(?:いています|いている|いたら|いた|いて|く))?',
  '(?<dEn>$enNumber|a)[\\s-]?(?<uEn>day|week)s?(?:\'s?)?',
  '(?<water>飲料水|飲み水|飲用水|飲む水|お水|水|${_kind}water\\b)',
  _anyOf('家族|世帯|大人|成人|我が家|わが家|非常用|災害用|備蓄用|防災用|緊急用|備蓄|の'),
  '(?<=[人名族帯らし日分間])で(?!す)',
  '(?:${_anyOf('for|of|the|a|an|my|our|family|household|storage|supply')})\\b',
];

/// "4人で3日分の水は？", "water for 4 people for 3 days": nothing that makes
/// it a sentence of its own. は only at the end: 水は非常用 asks something.
final _inPhrase = _oneOf([
  ..._basics,
  r'は(?=[\s、]*$)',
  '(?:震度[0-7][強弱]?の)?(?:大?地震|災害|停電|断水)に備えて',
  r'(?:amount|quantity|lit(?:re|er)s) of\b',
]);

/// Next to the sentence that asks: who, how long and why. No other verb.
final _context = [
  // Before the basics: "the water is off" starts like "the water".
  "(?:we are|we're|there are) (?<pWe>$enNumber)"
      r'(?=\s*(?:,|$)| in total\b| at home\b)',
  r"(?<alone>i live alone|(?:i am|i'm) (?:living )?alone|living alone|just me)\b",
  // The water is off: not the water asked for.
  '(?:断水|停電)(?:と(?=断水|停電))?',
  r"(?:the )?(?:tap )?water(?: supply)? (?:has been|is|was) (?:off|cut off)\b",
  _size,
  '震度[0-7][強弱]?',
  r'(?:in case of|in|during|after|for) (?:an? |the )?'
      r'(?:disaster|emergency|earthquake|power cut|blackout|outage)s?\b',
  ..._basics,
  _anyOf(
    'に備えます|に備えています|に備えて|避難しています|避難します|避難所|避難生活|自宅|'
    '災害|大地震|地震|ペットボトル|全員|全部で|合計|です|だと|なら|で|に|は|が',
  ),
  "(?:${_anyOf("we are|we're|i am|i'm|there are|will shelter|are sheltering|"
  'in total|at home|hello|hi')})\\b",
];

final _inContext = _oneOf(_context);

/// Next to "how much": words that ask for what is needed. Not of having,
/// costing, lasting or being allowed: "how much water do we have".
final _inAsking = _oneOf([
  _asks.pattern.replaceAll('${_kind}water', '(?<water>${_kind}water)'),
  ..._context,
  // "How much water do we have", "do we get at a shelter": not what is
  // needed. After "should" or "to" it is.
  r'(?<=\b(?:should|to)\b.*)(?:have|store|stock|stockpile|keep|get|buy|prepare|drink)\b',
  r'will (?=.*\bneed\b)|worth of\b|(?:can|could) you tell me\b|tell me\b',
  // Not "my family and 4 people".
  r'and(?=\s(?:we need|how much|how many)\b)',
  // How much is right, not "is a shelter all right?".
  '(?<=ば|たら|$_howMuchJa[でが]?|(?:分量|量)[でが])(?:いいですか|いいでしょうか|いい)',
  '(?<=$_howMuchJa(?:が)?)あれば',
  // Of the question itself, at its end: not "do we flee, how much ...".
  '(?<!避難し(?:ます|ています))(?:でしょうか|ですか|ますか|か)(?=[ねな\\s、]*(?:\$|教えて|知りたい))',
  _anyOf(
    '時|とき|場合|ため|ボトル|分量|総量|量|目安|必要|要りますか|要ります|要る|'
    'いりますか|いります|いるの|いる|用意|準備|ストック|'
    'しておけば|しておく|すれば|すべき|したい|備えれば|備える|備えたい|備え|'
    '買えば|買う|'
    '教えてください|教えて|知りたい|最低限|最低|少なくとも|'
    // Not と, も, や: they add people or things.
    'でしょう|になります|なの|だったら|を|ね|よ|な',
  ),
  // Not with, plus, other, more, each, me: they add or split people.
  '(?:${_anyOf('do|does|should|would|be|is|are|we|i|to|if|so|please|need|needs|'
  'needed|required|recommended|require|enough|people|adults|litres|liters|'
  'bottles')})\\b',
]);

/// Longest first, so that the whole word counts.
String _anyOf(String words) =>
    (words.split('|')..sort((a, b) => b.length.compareTo(a.length))).join('|');

/// One known piece. The order counts: the first that fits.
RegExp _oneOf(List<String> pieces) => RegExp(pieces.join('|'));
