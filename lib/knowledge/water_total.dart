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

  /// The passage (1-based) the rate is from. It is shown with the sum.
  final int passage;

  /// '3', '2.5': litres per person per day, as the guide gives it.
  String get rate => _litres(rateHundredths);

  /// Litres for everyone, for [days] days (or for one day).
  String get total => _litres(rateHundredths * people * (days ?? 1));

  static String _litres(int hundredths) =>
      (hundredths / 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  /// The sum for [question], when it is a plain question for an amount of
  /// drinking water ([readWaterQuestion]) and one of [hits] gives an
  /// amount per person per day. Passages from abroad (for [userRegion])
  /// are left out, and never stop a sum either: the US Army's figure for
  /// soldiers is not one for a family in Japan. A figure in any other
  /// passage counts, also one for babies or the elderly: if it is not the
  /// same plain figure, there is no sum.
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
    final rates = <int>{};
    int? from;
    for (final (i, h) in hits.indexed) {
      final p = h.passage;
      if (localityLevel(p.source.region, userRegion) == 0) continue;
      final heading = '${p.heading}\n${p.headingIn(lang)}';
      final shown = readWaterRates(p.textIn(lang), heading: heading);
      final original = readWaterRates(p.text, heading: heading);
      // "In summer 4 litres": a figure the app cannot read may be the one
      // that counts.
      if (shown.other || original.other) return null;
      rates
        ..addAll(shown.rates)
        ..addAll(original.rates);
      // The shortest passage says it most plainly: the line about water
      // before the whole list of supplies.
      if (shown.rates.isNotEmpty &&
          (from == null ||
              p.textIn(lang).length < hits[from].passage.textIn(lang).length)) {
        from = i;
      }
    }
    // Two different figures: not the app's choice to make.
    if (from == null || rates.length != 1) return null;
    return WaterTotal._(rates.single, people, days, from + 1);
  }
}

/// 1人1日3リットル / 3 litres of water per person per day.
final _rate = RegExp(
  '[1一]人(?:あたり|当たり|につき)?[、 ]?'
  r'[1一]日(?:あたり|当たり|につき)?[、 ]?(?:約|およそ)?\s?'
  r'(\d(?:\.\d{1,2})?)\s?(?:リットル|リッター|l(?![a-z]))|'
  r'(?<![\d.,])(\d(?:\.\d{1,2})?)\s?'
  r'(?:l|lit(?:re|er)s?)(?: of(?: drinking)? water)?'
  r' (?:per|a|each|for each) (?:person|adult),? (?:per|a|each|and) day\b',
);

/// All that may stand around the figure. Like the question, the line is
/// read by what the app knows: any other word (a second amount, cooking,
/// "up to", "not enough", the elderly) can change what the figure means.
final _around = RegExp(
  r'^(?:[\s、。,.:;()「」・*-]|[1-9]日(?:間)?分|(?:for )?[1-9] days?\b|'
  '飲料水|飲み水|飲用水|水|大人|成人|目安|必要|備蓄|用意|準備|'
  'とされています|されています|しましょう|してください|です|として|'
  '[はがをのとに]|'
  r'(?:drinking|water|for|adults?|a|an|the|as|is|are|guide|guideline|about|'
  r'approximately|needed|recommended|store|stock|keep|prepare|you|need|'
  r'should|of|have)\b)*$',
);

/// People whose amount is not the one for a household of adults, in a
/// heading or the line above: "For babies:".
final _forSome = RegExp(
  '子ども|子供|こども|乳|幼|児|赤ちゃん|歳|妊|高齢|年寄り|老人|患者|病|障|'
  '兵士|隊員|作業|ペット|犬|猫|生活用水|'
  r'\b(?:bab(?:y|ies)|infants?|child|children|kids?|toddlers?|pregnant|'
  r'nursing|elderly|older|seniors?|patients?|sick|ill|disab\w+|soldiers?|'
  r'troops?|workers?|pets?|dogs?|cats?)\b',
);

/// A line that is a heading: it counts for all lines below it.
final _headingLine = RegExp(r'^\s*[#【■□●◆◇<]|(?::|場合)\s*$');

/// An amount of water per day, in whatever words.
final _amount = RegExp(
  r'リットル|リッター|ガロン|\d\s?(?:cc|m?l)(?![a-z])|'
  r'\b(?:millilit|lit)(?:re|er)s?\b|\b(?:gallon|quart|pint)s?\b',
);
final _aDay = RegExp(
  r'[1一]日|毎日|/\s?日|日(?:あたり|当たり)|\b(?:day|daily)\b|24\s?(?:時間|h)',
);
final _drinking = RegExp('飲|drink');

/// The amounts of drinking water per person per day that [text] plainly
/// gives, in hundredths of a litre. Outside 2 to 5 litres it is not an
/// amount to prepare for a day. `other` is true when a line gives an amount
/// per day in any other way: "4 to 6 litres", "at least 4", for babies.
({Set<int> rates, bool other}) readWaterRates(
  String text, {
  String heading = '',
}) {
  final rates = <int>{};
  final title = plainText(heading);
  var other = false, forSome = _forSome.hasMatch(title), above = title;
  for (final line in plainText(text).split('\n')) {
    if (line.trim().isEmpty) continue;
    if (_amount.hasMatch(line) &&
        _aDay.hasMatch(line) &&
        (_drinking.hasMatch(line) ||
            _drinking.hasMatch(above) ||
            _drinking.hasMatch(title))) {
      final r = forSome || _forSome.hasMatch(above) ? null : _plainRate(line);
      r == null ? other = true : rates.add(r);
    }
    forSome =
        forSome || (_headingLine.hasMatch(line) && _forSome.hasMatch(line));
    above = line;
  }
  return (rates: rates, other: other);
}

int? _plainRate(String line) {
  final m = _rate.firstMatch(line);
  if (m == null ||
      line.length > 200 ||
      !_drinking.hasMatch(line) ||
      !_around.hasMatch(line.replaceRange(m.start, m.end, ' '))) {
    return null;
  }
  final r = (double.parse(m[1] ?? m[2]!) * 100).round();
  return r >= 200 && r <= 500 ? r : null;
}
