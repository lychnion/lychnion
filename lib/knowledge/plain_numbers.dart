// Text and numbers as people write them, in Japanese and English.

/// Lower case, with ordinary digits, letters and spaces for full-width ones.
String plainText(String s) => String.fromCharCodes([
  for (final r in s.runes)
    if (r >= 0xFF01 && r <= 0xFF5E)
      r - 0xFEE0
    else
      switch (r) {
        0x3000 || 0xA0 => 0x20,
        0x2113 => 0x6C, // ℓ
        0x301C => 0x7E, // 〜
        0x2019 => 0x27, // ’
        _ => r,
      },
]).toLowerCase().replaceAll('ひとり', '1人').replaceAll('ふたり', '2人');

const _units = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, //
  'seven': 7, 'eight': 8, 'nine': 9,
};
const _teens = {
  'ten': 10, 'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, //
  'fifteen': 15, 'sixteen': 16, 'seventeen': 17, 'eighteen': 18,
  'nineteen': 19,
};
const _tens = {
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, //
  'seventy': 70, 'eighty': 80, 'ninety': 90,
};

final _u = _units.keys.join('|'),
    _t = _teens.keys.join('|'),
    _ty = _tens.keys.join('|');

/// 4, four, twenty-five: a whole number below 10,000 in digits, or below
/// 100 in words. A word before or after it that belongs to the number
/// ("two hundred") is for the caller to notice.
final enNumber =
    '(?:(?<!\\d)\\d{1,4}(?!\\d)|\\b(?:(?:$_ty)(?:[\\s-](?:$_u))?|$_t|$_u)\\b)';

/// 4, 四, 二十五.
const jaNumber = '(?:(?<!\\d)\\d{1,4}(?!\\d)|[一二三四五六七八九十百千]{1,7})';

/// The value of a number in digits, English or Japanese words; null when
/// it is not a whole number the app can read.
int? wholeNumber(String s) => s.length <= 9 && RegExp(r'^\d+$').hasMatch(s)
    ? int.parse(s)
    : _english(s) ?? _kanji(s);

/// "nine hundred and five", "twenty-five".
int? _english(String s) {
  var total = 0, group = 0;
  var last = 0; // the kind of word before: 0 none, 1 unit, 2 tens, 3 hundred
  for (final w in s.split(RegExp(r'[\s-]+'))) {
    if (w == 'and' && last == 3) continue;
    if (_units[w] ?? _teens[w] case final n?) {
      if (last == 1 || (last == 2 && n > 9)) return null;
      group += n;
      last = 1;
    } else if (_tens[w] case final n?) {
      if (last == 1 || last == 2) return null;
      group += n;
      last = 2;
    } else if (w == 'hundred' && last != 3 && group < 10) {
      group = (group == 0 ? 1 : group) * 100;
      last = 3;
    } else if (w == 'thousand' && total == 0) {
      total = (group == 0 ? 1 : group) * 1000;
      group = 0;
      last = 3;
    } else {
      return null;
    }
  }
  return last == 0 ? null : total + group;
}

final _kanjiForm = RegExp(
  '^(?:([二三四五六七八九])?(千))?(?:([二三四五六七八九])?(百))?'
  r'(?:([二三四五六七八九])?(十))?([一二三四五六七八九])?$',
);

int? _kanji(String s) {
  final m = s.isEmpty ? null : _kanjiForm.firstMatch(s);
  if (m == null) return null;
  int digit(String? d) => d == null ? 1 : '一二三四五六七八九'.indexOf(d) + 1;
  int part(int unit, int size) =>
      m[unit] == null ? 0 : digit(m[unit - 1]) * size;
  return part(2, 1000) +
      part(4, 100) +
      part(6, 10) +
      (m[7] == null ? 0 : digit(m[7]));
}
