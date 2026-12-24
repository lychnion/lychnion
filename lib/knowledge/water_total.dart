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
    final rates = <int>{};
    int? from;
    for (final (i, h) in hits.indexed) {
      final p = h.passage;
      if (localityLevel(p.source.region, userRegion) == 0) continue;
      if (_forSome.hasMatch(plainText('${p.heading}\n${p.headingIn(lang)}'))) {
        continue;
      }
      final shown = waterRatesIn(p.textIn(lang));
      rates
        ..addAll(shown)
        ..addAll(waterRatesIn(p.text));
      // The shortest passage says it most plainly: the line about water
      // before the whole list of supplies.
      if (shown.isNotEmpty &&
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
  '(?<![0-9一二三四五六七八九十百])[1一]人(?:あたり|当たり|につき)?[、 ]?'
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

/// People whose amount is not the one for a household of adults, in the
/// heading or the line above: "For babies:".
final _forSome = RegExp(
  '子ども|子供|こども|乳|幼|児|赤ちゃん|歳|妊|高齢|年寄り|老人|患者|病|障|'
  '兵士|隊員|作業|ペット|犬|猫|生活用水|'
  r'\b(?:bab(?:y|ies)|infants?|child|children|kids?|toddlers?|pregnant|'
  r'nursing|elderly|older|seniors?|patients?|sick|ill|disab\w+|soldiers?|'
  r'troops?|workers?|pets?|dogs?|cats?)\b',
);

/// The amounts of drinking water per person per day that [text] plainly
/// gives, in hundredths of a litre. Outside 2 to 5 litres it is not an
/// amount to prepare for a day.
Set<int> waterRatesIn(String text) {
  final out = <int>{};
  var above = '';
  for (final line in plainText(text).split('\n')) {
    if (line.trim().isEmpty) continue;
    final m = _rate.firstMatch(line);
    if (m != null &&
        line.length <= 200 &&
        (line.contains('飲') || line.contains('drink')) &&
        _around.hasMatch(line.replaceRange(m.start, m.end, ' ')) &&
        !_forSome.hasMatch(above)) {
      final r = (double.parse(m[1] ?? m[2]!) * 100).round();
      if (r >= 200 && r <= 500) out.add(r);
    }
    above = line;
  }
  return out;
}
