// Text and numbers as people write them, in Japanese and English.

/// Lower case, with ordinary digits, letters and spaces for full-width ones.
String plainText(String s) =>
    String.fromCharCodes([
      for (final r in s.runes)
        if (r >= 0xFF01 && r <= 0xFF5E)
          r - 0xFEE0
        else
          switch (r) {
            0x3000 || 0xA0 => 0x20,
            0x2113 => 0x6C, // ℓ
            0x2019 => 0x27, // ’
            _ => r,
          },
    ]).toLowerCase().replaceAllMapped(
      // Not after a number: 4ひとり is not 41 people.
      RegExp('(?<![0-9$_kanji])(?:(ひとり)|ふたり)'),
      (m) => m[1] != null ? '1人' : '2人',
    );

const _small =
    'one two three four five six seven eight nine ten eleven twelve thirteen '
    'fourteen fifteen sixteen seventeen eighteen nineteen';
const _tens = 'twenty thirty forty fifty sixty seventy eighty ninety';
const _kanji = '一二三四五六七八九十百千';

/// 4, four, twenty-five: a whole number below 10,000 in digits, or below
/// 100 in words. A word before or after it that belongs to the number
/// ("two hundred") is for the caller to notice.
final enNumber = () {
  final small = _small.split(' '), units = small.take(9).join('|');
  return r'(?:(?<!\d)\d{1,4}(?!\d)|\b(?:'
      '(?:${_tens.replaceAll(' ', '|')})(?:[\\s-](?:$units))?|'
      '${small.reversed.join('|')})\\b)';
}();

/// 4, 四, 二十五.
const jaNumber = '(?:(?<!\\d)\\d{1,4}(?!\\d)|[$_kanji]{1,7})';

/// The value of what [enNumber] or [jaNumber] matched; null when it is
/// not a number after all (一一).
int? wholeNumber(String s) {
  if (int.tryParse(s) case final n?) return n;
  if (_kanji.contains(s[0])) return _japanese(s);
  var sum = 0;
  for (final w in s.split(RegExp(r'[\s-]'))) {
    final small = _small.split(' ').indexOf(w) + 1;
    sum += small > 0 ? small : (_tens.split(' ').indexOf(w) + 2) * 10;
  }
  return sum;
}

final _japaneseForm = RegExp(
  '^(?:([二三四五六七八九])?(千))?(?:([二三四五六七八九])?(百))?'
  r'(?:([二三四五六七八九])?(十))?([一二三四五六七八九])?$',
);

int? _japanese(String s) {
  final m = _japaneseForm.firstMatch(s);
  if (m == null) return null;
  int digit(String? d) => d == null ? 1 : _kanji.indexOf(d) + 1;
  int part(int unit, int size) =>
      m[unit] == null ? 0 : digit(m[unit - 1]) * size;
  return part(2, 1000) +
      part(4, 100) +
      part(6, 10) +
      (m[7] == null ? 0 : digit(m[7]));
}
