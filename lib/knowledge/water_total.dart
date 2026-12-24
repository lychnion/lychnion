// How much drinking water, multiplied by the app: the small answer models
// get the sum wrong (4 people for 3 days: 12 L instead of 36 L, #85), and
// too little water is dangerous. Only plain code, so the same question and
// passages always give the same result.
//
// It gives nothing rather than guess: whatever is not clearly one number
// of people and one number of days is left to the guide's own words.

import 'knowledge_package.dart';
import 'retriever.dart';

/// Litres per person per day (from a guide) × people × days.
class WaterTotal {
  const WaterTotal._(this._rate, this.people, this.days, this.passage);

  /// In hundredths of a litre, so that nothing is lost in the sum.
  final int _rate;
  final int people;

  /// Null when the question names no days: the amount is for one day.
  final int? days;

  /// The passage (1-based, as numbered for the model) the rate is from.
  final int passage;

  int get _total => _rate * people * (days ?? 1);

  /// '3', '2.5': litres per person per day, as the guide gives it.
  String get rate => _litres(_rate);

  /// Litres for everyone, for [days] days (or for one day).
  String get total => _litres(_total);

  static String _litres(int hundredths) =>
      (hundredths / 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  /// The sum as a fact for the model to repeat. Told only not to
  /// calculate, Gemma 4 E2B still did, and wrongly. A plain sentence: the
  /// models copied labels such as "Calculated from source [1]".
  String forModel(String lang) {
    final d = days;
    if (lang == 'ja') {
      return '$people人の${d == null ? '1日' : '$d日'}分の飲料水は、'
          '1人1日$rateリットルとして、$totalリットルです。'
          'ほかの計算はしないでください。';
    }
    return '$people ${people == 1 ? 'person needs' : 'people need'} '
        '$total litres of drinking water '
        '${d == null
            ? 'a day'
            : d == 1
            ? 'for 1 day'
            : 'for $d days'}, '
        'at $rate litres per person per day. Do not calculate anything else.';
  }

  /// The sum for [question], when it asks for an amount of drinking water
  /// for a number of people and one of [hits] gives an amount per person
  /// per day. Passages from abroad (for [userRegion]) are never used: the
  /// US Army's figure for soldiers is not one for a family.
  static WaterTotal? of(
    String question,
    List<Hit> hits, {
    required String lang,
    String userRegion = 'JP',
  }) {
    final q = _plain(question);
    if (!_asksForDrinkingWater(q)) return null;
    final count = _peopleAndDays(q);
    if (count == null) return null;
    final (people, days) = count;
    // One person, one day: the guide's own figure, nothing to add up.
    if (people == 1 && (days ?? 1) == 1) return null;
    final rates = <int, int>{};
    for (final (i, h) in hits.indexed) {
      if (localityLevel(h.passage.source.region, userRegion) == 0) continue;
      for (final text in {h.passage.textIn(lang), h.passage.text}) {
        for (final r in _ratesIn(_plain(text))) {
          rates.putIfAbsent(r, () => i + 1);
        }
      }
    }
    // Two guides with two figures: not the app's choice to make.
    if (rates.length != 1) return null;
    return WaterTotal._(rates.keys.single, people, days, rates.values.single);
  }

  /// [text] without the sentences that give litres which are neither in
  /// the question, nor in a local passage, nor this total: a sum the model
  /// made up, next to the right one. The same for a number of bottles that
  /// is not in the question (4 bottles of 2 L for 9 L), and for one that
  /// says the sources give no amount. Only for display.
  ///
  /// With [done] false (words still arriving), an unfinished last sentence
  /// is held back, so that a wrong amount never shows for a moment.
  String withoutOtherTotals(
    String text,
    String question,
    List<Hit> hits, {
    required String lang,
    String userRegion = 'JP',
    bool done = true,
  }) {
    final known = {
      _total,
      ..._amountsIn(question),
      for (final h in hits)
        if (localityLevel(h.passage.source.region, userRegion) > 0) ...{
          ..._amountsIn(h.passage.textIn(lang)),
          ..._amountsIn(h.passage.text),
        },
    };
    final bottles = _bottlesIn(question)..remove(_unread);
    known.remove(_unread);
    final sentences = [for (final m in _sentence.allMatches(text)) m.group(0)!];
    if (!done &&
        sentences.isNotEmpty &&
        !_sentenceEnd.hasMatch(sentences.last)) {
      sentences.removeLast();
    }
    return [
      for (final s in sentences)
        if (_amountsIn(s).every(known.contains) &&
            _bottlesIn(s).every(bottles.contains) &&
            !_noAmount.hasMatch(s))
          s,
    ].join().trim();
  }

  /// "Nine hundred litres", "four and a half bottles": never a known
  /// amount, as the app cannot read it.
  static const _unread = -1;

  static Set<int> _bottlesIn(String text) => {
    for (final m in _bottles.allMatches(_plain(text)))
      _hundredths(m.group(1)!) ?? _unread,
  };

  static Set<int> _amountsIn(String text) => {
    for (final m in _amount.allMatches(_plain(text)))
      _hundredths(m.group(1)!.replaceAll(',', '')) ?? _unread,
  };
}

// A dot between digits (3.5 L) ends no sentence.
final _sentence = RegExp(
  r'(?:[^。！？!?.\n]|\.(?=\d))+(?:[。！？!?\n]|\.(?!\d))*\s*',
);
final _sentenceEnd = RegExp(r'[。！？!?.\n]\s*$');

/// Lower case, with ordinary digits, letters and spaces for full-width ones.
String _plain(String s) => String.fromCharCodes([
  for (final r in s.runes)
    if (r >= 0xFF01 && r <= 0xFF5E)
      r - 0xFEE0
    else if (r == 0x3000 || r == 0xA0)
      0x20
    else if (r == 0x2113)
      0x6C // ℓ
    else if (r == 0x301C)
      0x7E // 〜
    else
      r,
]).toLowerCase().replaceAll('ひとり', '1人').replaceAll('ふたり', '2人');

// ---------------------------------------------------------------- numbers

const _enWords = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, //
  'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12,
  'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16,
  'seventeen': 17, 'eighteen': 18, 'nineteen': 19, 'twenty': 20,
  'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70,
  'eighty': 80, 'ninety': 90,
};

/// Numbers that are read but give no count: hundred, few, 数 (several).
const _vague = 'hundred|thousand|dozen|couple|few|several|half';

final _en = '(?:\\d+|\\b(?:${_enWords.keys.join('|')}|$_vague)\\b)';
const _ja = '(?:[0-9]+|[一二三四五六七八九十百千万数何半]+)';

/// The value of a number as matched by [_en] or [_ja]; null: no exact one.
int? _number(String s) =>
    int.tryParse(s) ?? _enWords[s] ?? (s.isEmpty ? null : _kanji(s));

int? _kanji(String s) {
  final m = RegExp(
    r'^(?:([二三四五六七八九])?(百))?(?:([二三四五六七八九])?(十))?([一二三四五六七八九])?$',
  ).firstMatch(s);
  if (m == null) return null;
  int digit(String? d) => d == null ? 0 : '一二三四五六七八九'.indexOf(d) + 1;
  int part(int d, int unit, int size) =>
      m[unit] == null ? 0 : (m[d] == null ? 1 : digit(m[d])) * size;
  return part(1, 2, 100) + part(3, 4, 10) + digit(m[5]);
}

int? _hundredths(String s) {
  final d = double.tryParse(s) ?? _number(s)?.toDouble();
  return d == null ? null : (d * 100).round();
}

/// An amount in litres, also as "$36$ L" or "12-litre".
final _amount = RegExp(
  '((?:\\d{1,3}(?:,\\d{3})+|\\d+)(?:\\.\\d+)?|$_ja|$_en)'
  r'[\s$-]*(?:\\text\{\s*)?(?:リットル|l(?![a-z])|lit(?:re|er)s?\b)',
);

/// "The sources do not say how much water 4 people need."
final _noAmount = RegExp(
  '(?:量|本数|リットル).*(?:ありません|されていません|書かれていません|できません)|'
  r"\b(?:not|no|cannot|can't|don't|doesn't)\b.*"
  r'\b(?:amount|total|quantity|how much|how many|calculat\w*)\b|'
  r'\b(?:amount|total|quantity)\b.*\b(?:not|cannot)\b',
  caseSensitive: false,
);

final _bottles = RegExp(
  '(\\d+(?:\\.\\d+)?|$_ja|$_en)'
  r'\s*(?:本|(?:(?:\d+|two|one)[\s-]?(?:l|lit(?:re|er)s?)\s+)?bottles?\b)',
);

// --------------------------------------------------------------- the rate

/// Two orders: 1人1日3リットル / 3 litres of water per person per day.
final _rateJa = RegExp(
  r'(?:(?<![0-9])1|(?<![一二三四五六七八九十百])一)人(?:あたり|当たり|につき)?[、\s]*'
  r'(?:1|一)日(?:あたり|当たり|につき)?[、\s]*(?:約|およそ|最低|少なくとも)?\s*'
  r'(\d+(?:\.\d+)?)\s*(?:リットル|l(?![a-z]))(?!\s*[~-])',
);
final _rateEn = RegExp(
  r'(?<![\d.,~-])(?<!\d\s?(?:to|or|-|–|~)\s?)(\d+(?:\.\d+)?)\s*'
  r'(?:l|lit(?:re|er)s?)(?:\s+of(?:\s+drinking)?\s+water)?'
  r'\s*(?:per|a|each|for each)\s+(?:person|adult),?\s*(?:per|a|each|and)\s+day\b',
);

/// The amounts per person per day in lines about drinking water. Not
/// water for daily use (生活用水), which is far more.
Iterable<int> _ratesIn(String text) sync* {
  for (final line in text.split(RegExp(r'[\n。※*]'))) {
    if (!RegExp('飲|drink').hasMatch(line)) continue;
    if (RegExp('生活用水|トイレ|flush|toilet|soldier|兵士').hasMatch(line)) continue;
    for (final m
        in _rateJa.allMatches(line).followedBy(_rateEn.allMatches(line))) {
      final r = _hundredths(m.group(1)!);
      if (r != null && r > 0 && r <= 1000) yield r;
    }
  }
}

// ----------------------------------------------------------- the question

/// Words with 水 or "water" in them that are not water to drink.
final _otherWater = RegExp(
  '断水|水道|洪水|浸水|水害|冠水|水没|水位|水圧|増水|雨水|海水|汚水|下水|排水|'
  '防水|撥水|放水|給水|水着|水筒|水曜|水路|水門|水泳|水漏れ|水ぶくれ|水たまり|香水|'
  '水中|水面|水深|水温|水辺|水死|水田|'
  r'\bwater[ -]?(?:proof|fall|melon|tight|logged|level|damage|heater|leak|tank)\w*',
);

/// Another use of water, another need (children, animals, hard exercise),
/// casualties, or a price: no sum for these.
final _notThis = RegExp(
  '生活用水|トイレ|便所|風呂|シャワー|入浴|洗|掃除|川の|川水|河川|川から|川で|井戸|湧き水|沢|'
  '湖|池の|プール|浄水|煮沸|沸か|ろ過|濾過|料理|調理|庭|植物|畑|'
  '登山|山で|山に|山小屋|トレッキング|ハイキング|縦走|キャンプ|遠足|マラソン|運動|スポーツ|'
  '兵士|自衛隊|軍|ペット(?!ボトル)|犬|猫|家畜|'
  '子ども|子供|こども|子連れ|赤ちゃん|赤ん坊|乳児|幼児|乳幼児|新生児|児童|園児|小学生|中学生|ベビー|息子|娘|'
  '死|亡|けが|怪我|ケガ|負傷|重傷|軽傷|行方|遺体|倒れ|値段|料金|価格|費用|円|'
  r'\b(?:toilets?|flush\w*|bath\w*|showers?|wash\w*|laundry|cleaning|rivers?|'
  r'lakes?|streams?|ponds?|wells|sea|ocean|rain\w*|flood\w*|rising|pools?|'
  r'garden\w*|plants?|purif\w*|filter\w*|boil\w*|disinfect\w*|cook\w*|'
  r'hik\w*|trek\w*|climb\w*|mountains?|camp\w*|marathon|sports?|exercise|'
  r'soldiers?|troops?|army|military|pets?|dogs?|cats?|animals?|livestock|'
  r'bab(?:y|ies)|infants?|toddlers?|newborns?|child|children|kids?|sons?|'
  r'daughters?|died|dead|dies|dying|killed|injur\w*|hurt|wounded|missing|'
  r'trapped|drown\w*|bodies|costs?|prices?|yen)\b',
);

final _amountAsked = RegExp(
  'どれ[くぐ]らい|どの[くぐ]らい|どれだけ|どれほど|何リットル|何l|何本|いくら|量|必要|備蓄|備え|'
  '蓄え|ストック|用意|準備|人分|日分|週間分|足り|要[りる]|いる|いります|'
  r'\bhow (?:much|many)\b|\blit(?:re|er)s?\b|\bbottles?\b|\bneed\w*\b|'
  r'\bstor(?:e|age|ing)\b|\bstock\w*\b|\bsupply\b|\bkeep\b|\benough\b|'
  r'\bamount\b|\bwater for\b',
);

bool _asksForDrinkingWater(String q) {
  if (_notThis.hasMatch(q)) return false;
  final water = RegExp(r'水|\bwater\b').hasMatch(q.replaceAll(_otherWater, ' '));
  return water && _amountAsked.hasMatch(q);
}

/// More people or days than this is no household or shelter question.
const _maxPeople = 1000, _maxDays = 31;

/// Lengths of time that are not whole days.
final _otherTime = RegExp(
  r'[ヶヵケカか箇]月|月分|年間|年分|[0-9一二三四五六七八九十]時間|半日|半月|泊|'
  r'\b(?:months?|years?|hours?|nights?|fortnights?)\b',
);

/// 1人1日, 1人あたり, "one person per day", 1日(に): rates, not counts.
final _perPersonPerDay = RegExp(
  '(?<![0-9一二三四五六七八九十百])[1一]人(?:'
  '(?:[1一]人)?(?:あたり|当たり|当り|につき|ずつ)|'
  '[の、 ]*(?=[1一]日(?!間|分)))|'
  r'\b(?:one|1) person,? (?:per|a|each|every) day\b',
);
final _perDay = RegExp('(?<![0-9一二三四五六七八九十百])[1一]日(?!間|分|目|前|後|以|[~、,-]|から|か)');

/// 12月3日, 四日市: a date, a place.
final _notDays = RegExp('[0-9一二三四五六七八九十]+月[0-9一二三四五六七八九十]+日|[四五八十廿]+日[市町]');

/// Another number right before: 3~4日, 3 or 4 days, 1.5 days.
final _rangeJa = '(?:($_ja)\\s*(?:[、,.~・/-]|から|か|や|と)\\s*)?';
final _rangeEn = '(?:($_en)\\s*(?:[,.~/–-]|to\\b|or\\b|and\\b)\\s*)?';

final _peopleJa = RegExp('$_rangeJa($_ja)\\s*[人名]');
final _peopleEn = RegExp(
  '$_rangeEn($_en)(?:\\s+of)?[\\s-]+'
  r'(?:people|persons?|adults?|family members|members|residents|us)\b',
);
final _groupEn = RegExp(
  '\\b(?:family|household|group|party|team) of ($_en)|'
  "\\b(?:we are|we're|there are) ($_en)"
  r'(?=\s*(?:$|[.,;!?])|\s+(?:in|here|at)\b)',
);
final _alone = RegExp(
  r"\b(?:live|living|lives|am|i'm) (?:here )?alone\b|\bjust me\b|\bby myself\b",
);
final _daysJa = RegExp('$_rangeJa($_ja)\\s*(日|週間)');
final _daysEn = RegExp('$_rangeEn($_en|\\ba)(?:\\s+of)?[\\s-]+(day|week)s?\\b');

/// People who come on top of a number: 友達2人, あと2人, "with 4 people".
final _morePeople = RegExp(
  r'(?:友達|友人|ともだち|仲間|親戚|親族|知人|客|祖父母|両親|孫|兄弟|姉妹|隣人|同僚)[がはもの、 ]*$|'
  r'(?:と|や|\+|プラス|あと|他に?|ほかに?|もう|さらに|追加で?)\s*$|'
  r'\b(?:and|with|plus|another|other|extra|additional|nearly|under|over|than|'
  r'least|most|up to)\s+$',
);
final _peopleGoOn = RegExp(
  '^\\s*(?:以上|以下|以内|未満|超|弱|強|余り|あまり|目|部屋|用|乗|前|席|組|部|と(?!も)|や|か|'
  'または|もしくは|プラス|\\+|~|から|&|plus\\b|or\\b|to\\s+$_en|[–-]\\s*$_en|'
  'and\\s+(?:me|my|i|myself|an?|another|some|other|his|her|their|our|'
  '$_en(?!\\s*-?\\s*(?:day|week)))\\b)',
);
final _otherPeople = RegExp(
  '$_en\\s+(?:more|other|others|extra|additional|friends?|guests?|'
  r'neighbou?rs?|men|women|boys?|girls?|relatives?|parents?|grandparents?|'
  r'roommates?|colleagues?|visitors?|seniors?)\b',
);
final _daysBefore = RegExp(
  r'(?:あと|もう|さらに|\+|プラス)\s*$|'
  r'\b(?:another|other|extra|additional|nearly|under|than|most|up to|in|'
  r'within|after|every|per|times|half)\s+$',
);
final _daysGoOn = RegExp(
  '^(?:間|分)*\\s*(?:以上|以下|以内|未満|超|弱|強|余り|あまり|前|後|目|ごと|おき|ぶり|~|から|'
  'か(?!か)|や|または|もしくは|まで|に(?!わた|必要|いる|要)|と(?!も)|酔|曜|\\+|ago\\b|'
  'later\\b|earlier\\b|old\\b|before\\b|after\\b|or\\b|plus\\b|to\\s+$_en|'
  '[–-]\\s*$_en|and\\s+a\\s+half\\b)',
);

/// How many people, and for how many days if the question says so. Null
/// without a clear number of people. Days alone give nothing either: "9 L"
/// for one person is too easily read as the amount for all.
(int, int?)? _peopleAndDays(String question) {
  if (_otherTime.hasMatch(question) || _otherPeople.hasMatch(question)) {
    return null;
  }
  final q = question
      .replaceAll(_notDays, ' ')
      .replaceAll(_perPersonPerDay, ' ')
      .replaceAll(_perDay, ' ');
  final people = <int>{}, days = <int>{};
  // False: a number that is not clear, so no sum at all.
  bool read(RegExp what, Set<int> into, RegExp before, RegExp after) {
    for (final m in what.allMatches(q)) {
      final number = m.group(2)!;
      if (number.contains('何')) continue; // 何日分: the question itself
      final n = number == 'a' ? 1 : _number(number);
      final unit = m.groupCount > 2 ? m.group(3) : null;
      // "a day": per day, no count.
      if (number == 'a' && unit == 'day') continue;
      if (n == null ||
          m.group(1) != null ||
          before.hasMatch(q.substring(0, m.start)) ||
          after.hasMatch(q.substring(m.end))) {
        return false;
      }
      into.add(unit == '週間' || unit == 'week' ? n * 7 : n);
    }
    return true;
  }

  if (!read(_peopleJa, people, _morePeople, _peopleGoOn) ||
      !read(_peopleEn, people, _morePeople, _peopleGoOn) ||
      !read(_daysJa, days, _daysBefore, _daysGoOn) ||
      !read(_daysEn, days, _daysBefore, _daysGoOn)) {
    return null;
  }
  for (final m in _groupEn.allMatches(q)) {
    final n = _number((m.group(1) ?? m.group(2))!);
    if (n == null || _peopleGoOn.hasMatch(q.substring(m.end))) return null;
    people.add(n);
  }
  if (_alone.hasMatch(q)) people.add(1);
  // Two different numbers: which one counts is a guess.
  if (people.length != 1 || days.length > 1) return null;
  final p = people.single, d = days.firstOrNull;
  if (p < 1 || p > _maxPeople || (d != null && (d < 1 || d > _maxDays))) {
    return null;
  }
  return (p, d);
}
