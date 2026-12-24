// How much drinking water, multiplied by the app: the small answer models
// get the sum wrong (4 people for 3 days: 12 L instead of 36 L, #85), and
// too little water is dangerous. Only plain code, so the same question and
// passages always give the same result, or nothing.

import 'knowledge_package.dart';
import 'plain_numbers.dart';
import 'retriever.dart';
import 'water_question.dart';

/// Litres per person per day (from a guide) × people × days.
class WaterTotal {
  const WaterTotal._(this.rateHundredths, this.people, this.days, this.passage);

  /// In hundredths of a litre, so that nothing is lost in the sum.
  final int rateHundredths;
  final int people;

  /// Null when the question names no days: the amount is for one day.
  final int? days;

  /// The passage (1-based, as numbered for the model) the rate is from.
  final int passage;

  /// '3', '2.5': litres per person per day, as the guide gives it.
  String get rate => _litres(rateHundredths);

  /// Litres for everyone, for [days] days (or for one day).
  String get total => _litres(rateHundredths * people * (days ?? 1));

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

  /// The sum for [question], when it is a plain question for an amount of
  /// drinking water ([readWaterQuestion]) and one of [hits] gives an
  /// amount per person per day. Passages from abroad (for [userRegion])
  /// are never used: the US Army's figure for soldiers is not one for a
  /// family.
  static WaterTotal? of(
    String question,
    List<Hit> hits, {
    required String lang,
    String userRegion = 'JP',
  }) {
    final asked = readWaterQuestion(question);
    if (asked == null) return null;
    final (:people, :days) = asked;
    // One person, one day: the guide's own figure, nothing to add up.
    if (people == 1 && (days ?? 1) == 1) return null;
    final rates = <int, int>{};
    for (final (i, h) in hits.indexed) {
      if (localityLevel(h.passage.source.region, userRegion) == 0) continue;
      final p = h.passage;
      if (_forOthers.hasMatch(
        '${p.heading}\n${p.headingIn(lang)}'.toLowerCase(),
      )) {
        continue;
      }
      for (final text in {p.textIn(lang), p.text}) {
        for (final r in waterRatesIn(text)) {
          rates.putIfAbsent(r, () => i + 1);
        }
      }
    }
    // Two guides with two figures: not the app's choice to make.
    if (rates.length != 1) return null;
    return WaterTotal._(rates.keys.single, people, days, rates.values.single);
  }
}

/// 1人1日3リットル / 3 litres of water per person per day.
final _rateJa = RegExp(
  '(?<![0-9一二三四五六七八九十百])[1一]人(?:あたり|当たり|につき)?[、 ]?'
  r'[1一]日(?:あたり|当たり|につき)?[、 ]?(?:約|およそ)?\s?'
  r'(\d{1,2}(?:\.\d{1,2})?)\s?(?:リットル|リッター|l(?![a-z]))',
);
final _rateEn = RegExp(
  r'(?<![\d.,])(\d{1,2}(?:\.\d{1,2})?)\s?'
  r'(?:l|lit(?:re|er)s?)(?: of(?: drinking)? water)?'
  r' (?:per|a|each|for each) (?:person|adult),? (?:per|a|each|and) day\b',
);

/// Not an amount to have: water for daily use, a limit, a range, a
/// negation, or a figure for children or soldiers.
final _notPlain = RegExp(
  '生活用水|トイレ|以上|以下|以内|未満|超|まで|最大|最低|最小|上限|下限|少なくとも|'
  'ない|ません|不足|足り|[~〜～]|から|または|'
  '子ども|子供|こども|乳|幼|児|赤ちゃん|歳|妊|兵士|隊員|'
  r'\d\s?[-–]\s?\d|\b(?:flush\w*|toilets?|up to|at most|at least|less|more|'
  r"max\w*|min\w*|limit\w*|over|under|between|to \d|or|not|never|no|don't|"
  r'cannot|too|only|bab(?:y|ies)|infants?|child|children|kids?|toddlers?|'
  r'pregnant|soldiers?|troops?)\b',
);

/// Headings over figures that are not for a household of adults.
final _forOthers = RegExp(
  '子ども|子供|こども|乳|幼児|赤ちゃん|妊|兵士|隊員|生活用水|'
  r'\b(?:bab(?:y|ies)|infants?|child|children|kids?|toddlers?|pregnant|'
  r'soldiers?|troops?)\b',
);

/// A line or sentence; a dot between digits (2.5) ends none.
final _part = RegExp(r'(?:[^\n。※*.]|\.(?=\d))+');

/// The plain amounts of drinking water per person per day in [text], in
/// hundredths of a litre. Outside 2 to 5 litres it is not an amount to
/// prepare for a day.
Iterable<int> waterRatesIn(String text) sync* {
  for (final m in _part.allMatches(plainText(text))) {
    final part = m.group(0)!;
    if (!part.contains('飲') && !part.contains('drink')) continue;
    final found = [..._rateJa.allMatches(part), ..._rateEn.allMatches(part)];
    if (found.length != 1 || _notPlain.hasMatch(part)) continue;
    final r = (double.parse(found.single.group(1)!) * 100).round();
    if (r >= 200 && r <= 500) yield r;
  }
}
