// Next to the app's own amount of water, the AI's text may give another
// one. Only a sentence with an amount that is wrong for these people is
// left out; advice and warnings stay.

import 'dart:math' as math;

import 'plain_numbers.dart';
import 'water_total.dart';

/// A longer text is shown as it is: no model answer is that long.
const maxFilteredText = 4000;

/// [text] without the sentences whose litres or bottles are wrong for [w].
///
/// Right are the guide's figure, that figure times the people and days the
/// sentence is about, and any amount in [passages], the texts of the
/// sources listed under the answer. "For four people 12 litres" is right
/// only for a sentence about one day.
///
/// Also left out: a sentence that only says the sources give no amount
/// (the app's line does), and [noSource], the fixed "no answer" texts.
/// Markdown marks are taken off, so none is left without its partner.
///
/// With [done] false (words still arriving), an unfinished last sentence
/// is held back, so that a wrong amount never shows for a moment.
String withoutWrongAmounts(
  String text,
  WaterTotal w, {
  required Iterable<String> passages,
  Iterable<String> noSource = const [],
  bool done = true,
}) {
  if (text.length > maxFilteredText) return text;
  final clean = text
      .replaceAll(RegExp(r'\*\*|__|`'), '')
      .replaceAll(RegExp(r'^#{1,6} ', multiLine: true), '');
  final (:sentences, :complete) = _sentences(clean);
  if (!done && !complete && sentences.isNotEmpty) sentences.removeLast();
  final inPassages = {
    for (final p in passages)
      for (final a in _amountsIn(plainText(p))) a.hundredths,
  };
  final size = _bottleSize(plainText(clean));
  final none = {for (final n in noSource) _bare(n)};
  return [
    for (final s in sentences)
      if (!none.contains(_bare(s)) &&
          !_saysNoAmount(plainText(s)) &&
          !_isWrong(plainText(s), w, inPassages, size))
        s,
  ].join().replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

String _bare(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s。.!！]'), '');

// -------------------------------------------------------------- sentences

final _abbreviation = RegExp(
  r'(?:^|[\s(])(?:approx|e\.g|i\.e|eg|ie|ca|vs|no|max|min|incl|dr|mr|mrs|st)$',
);
final _listMark = RegExp(r'\s{0,8}(?:\d{1,2}[.)]|[-*・•])\s');

/// Sentences with their end marks and the space after them, so joining
/// them gives the text back. A list mark belongs to what follows it.
({List<String> sentences, bool complete}) _sentences(String t) {
  final out = <String>[];
  var start = 0, i = 0;
  var lineStart = true;
  while (i < t.length) {
    if (lineStart) {
      lineStart = false;
      if (_listMark.matchAsPrefix(t, i) case final m?) {
        i = m.end;
        continue;
      }
    }
    final c = t[i];
    final ends = switch (c) {
      '。' || '！' || '？' || '!' || '?' || '\n' => true,
      '.' =>
        (i + 1 == t.length || ' \n"\')”」'.contains(t[i + 1])) &&
            !_abbreviation.hasMatch(
              t.substring(i < 8 ? 0 : i - 8, i).toLowerCase(),
            ),
      _ => false,
    };
    i++;
    if (!ends) continue;
    var newLine = c == '\n';
    while (i < t.length && '。！？!?.」』）)”"\' \n'.contains(t[i])) {
      newLine = newLine || t[i] == '\n';
      i++;
      // Spaces after a new line belong to the next line's list mark.
      if (t[i - 1] == '\n') break;
    }
    out.add(t.substring(start, i));
    start = i;
    lineStart = newLine;
  }
  if (start < t.length) out.add(t.substring(start));
  return (sentences: out, complete: start >= t.length);
}

// ---------------------------------------------------------------- amounts

const _enWord =
    '(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|'
    'thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|'
    'thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand)';

/// Digits (1,260 or 4.5), or a whole phrase in words, so that "nine
/// hundred" is never read as a part of it.
const _amountNumber =
    r'(?:(?<![\d.,])(?:\d{1,3}(?:,\d{3}){1,2}|\d{1,6})(?:\.\d{1,3})?(?!\d)|'
    '\\b$_enWord(?:(?:[\\s-]|\\sand\\s)$_enWord){0,6}\\b|'
    '(?<![一二三四五六七八九十百千])[一二三四五六七八九十百千]{1,7})'
    r'(?:\sand\sa\shalf)?';

const _gap = r'[\s$-]{0,3}(?:\\text\{\s?)?';
const _litre = r'(?:リットル|リッター|l(?![a-z])|lit(?:re|er)s?\b)';

/// Litres, millilitres or gallons, also "36〜40リットル" and "$36$ L". Not
/// the size of a bottle.
final _amount = RegExp(
  '(?:($_amountNumber)\\s{0,2}(?:[~–-]|から|to|or)\\s{0,2})?'
  '($_amountNumber)$_gap'
  '(?:($_litre)|(ml\\b|ml(?=[^a-z])|cc|ミリリットル)|(gallons?\\b|ガロン))'
  r'(?!の?(?:入り?の?)?\s?(?:ペットボトル|ボトル|容器|ポリタンク|タンク)|'
  r'[\s-](?:plastic |pet )?(?:bottles?|containers?|jugs?|tanks?)\b)',
);

/// "4 × 3 = 12", with no unit after it.
final _result = RegExp(
  '=[\\s\$]{0,3}($_amountNumber)'
  '(?!$_gap(?:$_litre|ml|cc|ミリ|gallon|ガロン|人|日|people|days?|/))',
);

/// Hundredths of a litre (-1 for a number the app cannot read, which is
/// never right), and where the amount stands.
typedef _Amount = ({int hundredths, bool gallons, int start, int end});

Iterable<_Amount> _amountsIn(String s) sync* {
  for (final m in _amount.allMatches(s)) {
    final unit = m.group(4) != null
        ? 0.001
        : m.group(5) != null
        ? 3.785
        : 1.0;
    for (final n in [?m.group(1), m.group(2)!]) {
      final v = _value(n);
      yield (
        hundredths: v == null ? -1 : (v * unit * 100).round(),
        gallons: m.group(5) != null,
        start: m.start,
        end: m.end,
      );
    }
  }
}

double? _value(String s) {
  const half = ' and a half';
  if (s.endsWith(half)) {
    final n = _value(s.substring(0, s.length - half.length));
    return n == null ? null : n + 0.5;
  }
  return double.tryParse(s.replaceAll(',', '')) ?? wholeNumber(s)?.toDouble();
}

final _perPersonPerDay = RegExp(
  '[1一]人(?:あたり|当たり|につき)?[、の ]?[1一]日(?!間|分)(?:あたり|当たり)?|'
  r'\b(?:per|a|each) (?:person|adult),? (?:per|a|each) day\b|'
  r'\b(?:per|a|each) day,? (?:per|for each) (?:person|adult)\b|'
  r'/\s?person\s?/\s?day\b',
);
final _perDay = RegExp(
  '(?<![0-9一二三四五六七八九十])[1一]日|毎日|/日|'
  r'\b(?:per|a|each|every|one|1) day\b|\bdaily\b|/day\b',
);
final _perPerson = RegExp(
  '(?<![0-9一二三四五六七八九十百])[1一]人|それぞれ|'
  r'\b(?:per|each|one|1|a|every) (?:person|adult)\b|\beach\b(?! day)',
);
final _duration = RegExp(
  '($jaNumber)\\s?(日|週間)|($enNumber|\\ba)[\\s-](day|week)s?\\b',
);

/// Whether an amount in the sentence [s] is wrong for [w].
bool _isWrong(String s, WaterTotal w, Set<int> inPassages, double? size) {
  final amounts = [
    ..._amountsIn(s),
    if (RegExp(r'[×✕*x]|\\times').hasMatch(s))
      for (final m in _result.allMatches(s))
        (
          hundredths: ((_value(m.group(1)!) ?? -0.01) * 100).round(),
          gallons: false,
          start: m.start,
          end: m.end,
        ),
  ];
  final counts = [for (final m in _bottles.allMatches(s)) _value(m.group(1)!)];
  if (amounts.isEmpty && counts.isEmpty) return false;

  // What the sentence is about: which days, and one person or all. The
  // same length, so places stay.
  final rest = s.replaceAllMapped(
    _perPersonPerDay,
    (m) => ' ' * (m.end - m.start),
  );
  final days = {
    for (final m in _duration.allMatches(rest))
      (_days(m.group(1) ?? m.group(3)!)) *
          (m.group(2) == '週間' || m.group(4) == 'week' ? 7 : 1),
  };
  // "1日", "one day" are read per amount below.
  final named = days.where((d) => d > 1).toSet();
  final perPerson = _perPerson.hasMatch(rest);
  Set<int> rightFor(Iterable<int> days) => {
    for (final d in days) ...{
      w.rateHundredths * w.people * d,
      if (perPerson) w.rateHundredths * d,
    },
  };
  bool aDay(_Amount a) => _perDay.hasMatch(
    rest.substring(
      math.max(0, a.start - _near),
      math.min(rest.length, a.end + _near),
    ),
  );
  final whole = rightFor(named.isEmpty ? [w.days ?? 1] : named);
  final oneDay = rightFor([1]);
  // A step on the way to the right total: 3 × 4 = 12, 12 × 3 = 36.
  final steps =
      s.contains('=') && amounts.any((a) => whole.contains(a.hundredths));
  bool ok(_Amount a) =>
      a.hundredths == w.rateHundredths ||
      whole.contains(a.hundredths) ||
      (steps || aDay(a)) && oneDay.contains(a.hundredths) ||
      inPassages.contains(a.hundredths) ||
      // Gallons are rounded.
      a.gallons && whole.any((r) => (a.hundredths - r).abs() <= r * 0.03);
  if (!amounts.every(ok)) return true;

  if (counts.isEmpty) return false;
  final per = _bottleSize(s) ?? size;
  if (per == null || per <= 0) return true;
  // A part of a bottle is a bottle to buy.
  final enough = {for (final r in whole) (r / 100 / per - 1e-9).ceil()};
  return !counts.every(enough.contains);
}

/// How near "a day" must stand to an amount to be about it: not in "12
/// litres for three days, 3 litres a day each".
const _near = 14;

int _days(String s) => s == 'a' ? 1 : wholeNumber(s) ?? 0;

// ---------------------------------------------------------------- bottles

final _bottles = RegExp(
  '($_amountNumber)'
  r'(?:\s?本(?![当体的来日人])|'
  '[\\s-](?:$_amountNumber[\\s-]?(?:$_litre)[\\s-])?'
  r'(?:plastic |pet )?bottles?\b)',
);
final _size = RegExp(
  '($_amountNumber)[\\s-]?(?:($_litre)|ml|ミリリットル)'
  r'(?:の?(?:入り?の?)?\s?(?:ペットボトル|ボトル)|[\s-](?:plastic |pet )?bottles?\b)',
);

/// The size of the bottles [s] names, in litres; null without one size.
double? _bottleSize(String s) {
  final sizes = {
    for (final m in _size.allMatches(s))
      ?(m.group(2) != null
          ? _value(m.group(1)!)
          : (_value(m.group(1)!) ?? 0) / 1000),
  };
  return sizes.length == 1 ? sizes.single : null;
}

// ------------------------------------------------ "the sources do not say"

final _namesSources = RegExp(
  r'資料|情報|出典|\b(?:sources?|information|guides?|passages?)\b',
);
final _amountWord = RegExp(
  r'量|本数|リットル|合計|\b(?:amount|total|quantity|litres?|liters?|'
  r'how much|how many|number of)\b',
);
final _missing = RegExp(
  '(?:記載|記述|情報|説明|明記)(?:は|が)?(?:され)?(?:ていません|ていない|ありません|ない)|'
  '書かれていません|書かれていない|示されていません|'
  r"\b(?:do|does|did|is|are)(?: not|n't)\s(?:\w+\s){0,2}"
  r'(?:mention|state|specify|say|contain|provide|give|include|cover|list|'
  r'mentioned|stated|specified|provided|given|included|listed)\b|'
  r'\bno (?:specific )?information\b',
);

/// Advice or a warning: never left out for the rule above.
final _advises = RegExp(
  'ください|ましょう|いけません|べき|危険|減らす|減らさ|'
  r'\b(?:never|avoid|must|should|danger\w*|less than|instead|but|however)\b',
);

bool _saysNoAmount(String s) =>
    _missing.hasMatch(s) &&
    _namesSources.hasMatch(s) &&
    _amountWord.hasMatch(s) &&
    !_advises.hasMatch(s);
