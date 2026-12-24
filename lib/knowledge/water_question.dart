// Reads "how much water for 4 people for 3 days?" by an allow-list: every
// word of the question must be one the app knows. One word left over (a
// baby, a grandmother, three groups, washing, a wound) can change the
// amount, so then nothing is read. Losing a good question is fine; too
// little water is not.

import 'plain_numbers.dart';

/// A longer question holds more than one plain question.
const maxWaterQuestion = 200;

/// More people or days than this is no household or shelter question.
const _maxPeople = 1000, _maxDays = 31;

/// The people and days [question] names, when it asks for drinking water
/// for them and says nothing else. Days are null when it names none (or
/// asks per day); null when the question is anything else.
({int people, int? days})? readWaterQuestion(String question) {
  if (question.length > maxWaterQuestion) return null;
  final q = plainText(question);
  int? people, days;
  var water = false, perDay = false;
  for (var at = 0; at < q.length;) {
    final m = _known.matchAsPrefix(q, at) as RegExpMatch?;
    if (m == null || m.end == at) return null;
    at = m.end;
    if (m.namedGroup('water') != null) {
      water = true;
    } else if (m.namedGroup('perDay') != null) {
      perDay = true;
    } else if (m.namedGroup('alone') != null) {
      if (people != null) return null;
      people = 1;
    } else if (_first(m, const ['pJa', 'pEn', 'pOf', 'pWe']) case final n?) {
      // A second number of people: which one counts is a guess.
      if (people != null) return null;
      people = wholeNumber(n);
      if (people == null) return null;
    } else if (_first(m, const ['dJa', 'dEn']) case final n?) {
      if (days != null) return null;
      final unit = m.namedGroup('uJa') ?? m.namedGroup('uEn')!;
      days = n == 'a' ? 1 : wholeNumber(n);
      if (days == null) return null;
      if (unit == '週間' || unit == 'week') days *= 7;
    }
  }
  if (!water || people == null || (perDay && days != null)) return null;
  if (people < 1 || people > _maxPeople) return null;
  if (days != null && (days < 1 || days > _maxDays)) return null;
  return (people: people, days: days);
}

String? _first(RegExpMatch m, List<String> groups) {
  for (final g in groups) {
    if (m.namedGroup(g) case final s?) return s;
  }
  return null;
}

String _anyOf(List<String> words) =>
    ([...words]..sort((a, b) => b.length.compareTo(a.length))).join('|');

/// One known piece of a question. The order counts: the first that fits.
final _known = RegExp(
  [
    // A dot or comma between digits is part of a number (1.5 days).
    r'\s+|[、。!?;:・]|[.,](?!\d)|(?<!\d)[.,]',
    // --- people
    '(?:お)?(?<pJa>$jaNumber)\\s?[人名](?:家族|世帯|暮らし|分)?',
    '(?<pEn>$enNumber)[\\s-]?(?:people|persons?|adults?|family members|of us)\\b',
    '(?:family|household) of (?<pOf>$enNumber)(?:\\s(?:people|persons|adults))?\\b',
    "(?:we are|we're|there are) (?<pWe>$enNumber)"
        r'(?=\s*(?:[.,;!?]\s|[.,;!?]?$| in total\b| at home\b))',
    r"(?<alone>i live alone|(?:i am|i'm) (?:living )?alone|living alone|just me)\b",
    // --- days. "7日は", "7日に", "7日の地震": a date. "1日(に)": per day.
    '(?<perDay>[1一]日(?![間分はがも])(?:あたり|当たり|に)?|'
        r'(?:per|a|each|every) day\b|daily\b)',
    '(?<dJa>$jaNumber)\\s?(?<uJa>週間|日(?=[間分])|日(?!\\s?[はにがも]|[の、。\\s]{0,2}(?:大?地震|災害)))[間]?(?:分)?',
    '(?<dEn>$enNumber|a)[\\s-]?(?<uEn>day|week)s?(?:\'s?)?(?![\\w-])',
    // --- bottles, by their size only
    r'\d{1,2}(?:\.\d)?\s?(?:リットル|l)の?(?=ペットボトル|ボトル)',
    r'(?:\d{1,2}(?:\.\d)?|one|two)[\s-]?(?:l|lit(?:re|er)s?)[\s-](?=bottles?\b)',
    // --- the water is off (not the water asked for)
    '(?:断水|停電)(?:と(?=断水|停電))?',
    r"(?:the )?(?:tap )?water(?: supply)? (?:has been|is|was) (?:off|cut off)\b",
    // --- water to drink
    '(?<water>飲料水|飲み水|飲用水|飲む水|お水|水|'
        r'(?:drinking |emergency |bottled )?water\b)',
    // --- where and why
    '震度[0-7][強弱]?',
    'に(?=備え|必要|要[りる])',
    r'(?:in case of|in|during|after|for) (?:an? |the )?'
        r'(?:disaster|emergency|earthquake|power cut|blackout|outage)s?\b',
    // Not "my family and 4 people".
    r'and(?=\s(?:we need|how much|how many)\b)',
    'in total\\b|at home\\b|can you tell me\\b|tell me\\b',
    _anyOf(_jaWords),
    '(?:${_anyOf(_enWords)})\\b',
  ].join('|'),
);

const _jaWords = [
  // Who and where.
  '家族', '世帯', '大人', '成人', '全員', '合計', '全部で', '我が家', 'わが家', '自宅', //
  '避難所に', '避難所', '避難生活', '避難', 'ペットボトル', 'ボトル',
  // Why.
  '非常用', '災害用', '備蓄用', '防災用', '緊急用', '非常時', '災害時', '災害', '大地震', '地震', '防災', //
  'に備えて', 'のために', 'ため', 'の場合', '場合', 'とき', '時',
  '続いています', '続いている', '続いて', '続く', '続いた', '続いたら', 'です',
  // Asking.
  'どれくらい', 'どれぐらい', 'どのくらい', 'どのぐらい', 'どれだけ', 'どれほど', '何リットル', '何l', '何本', //
  'いくら',
  '量',
  '分量',
  '総量',
  '目安',
  '必要',
  'いりますか',
  'いります',
  'いるの',
  'いる',
  '要りますか',
  '要ります',
  '要る',
  '用意',
  '準備',
  '備蓄',
  '備えます',
  '備えたい',
  'したい',
  '備えれば',
  '備える',
  '備えて',
  '備え',
  'ストック',
  '蓄え',
  '買えば',
  '買う',
  '置いておけば',
  'しておけば',
  'しておく',
  'すれば',
  'すべき',
  'したら',
  'あれば',
  'いいですか',
  'いい',
  '良い',
  'よい',
  '足ります', '足りる', '過ごす', '教えてください', '教えて', '知りたい', '最低限', '最低', '少なくとも',
  // Grammar. Not と, も, や: they add people or things.
  'でしょうか',
  'でしょう',
  'ですか',
  'ますか',
  'しますか',
  'します',
  'する',
  'になりますか',
  'なの',
  'なら',
  'だと', //
  'だったら', 'では', 'には', 'は', 'が', 'を', 'の', 'で', 'か', 'ね', 'よ', 'な',
];

const _enWords = [
  // Not with, plus, other, more, each, me: they add or split people.
  'how much',
  'how many',
  'what',
  'is',
  'are',
  'do',
  'does',
  'should',
  'would', //
  'will',
  'can',
  'there are',
  'we',
  'i',
  'it',
  'the',
  'a',
  'an',
  'my',
  'our',
  'of',
  'for',
  'to', 'if', 'so', 'please', 'hello', 'hi', 'have', 'need', 'needs',
  'needed', 'required', 'require', 'enough', 'amount', 'quantity', 'worth',
  'store', 'storing', 'storage', 'stock', 'stockpile', 'supply', 'keep',
  'get', 'buy', 'prepare', 'drink', 'shelter', 'sheltering', 'stay',
  'evacuate', 'family', 'household', 'people', 'adults', 'home', 'total',
  'litres', 'litre', 'liters', 'liter', 'bottles', 'bottle',
];
