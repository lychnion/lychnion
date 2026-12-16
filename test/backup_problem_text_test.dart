import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion/publish/key_actions.dart';
import 'package:lychnion_format/lychnion_format.dart';

void main() {
  test('every backup problem has its own text in each language', () {
    for (final lang in ['en', 'ja']) {
      final l = lookupAppLocalizations(Locale(lang));
      final texts = {
        for (final p in KeyBackupProblem.values) backupProblemText(l, p),
      };
      expect(texts, hasLength(KeyBackupProblem.values.length), reason: lang);
      expect(texts.every((t) => t.isNotEmpty), isTrue, reason: lang);
    }
  });

  test('a backup without a revocation is not called damaged, and the text '
      'does not send anyone to restore it (lychnion/lychnion#145)', () {
    final l = lookupAppLocalizations(const Locale('en'));
    final t = backupProblemText(l, KeyBackupProblem.noRevocation);
    expect(t, isNot(l.publishBackupDamaged));
    expect(t, contains('no ready-made revocation'));
    // Lychnion's root must never be put on a device's disk.
    expect(t.toLowerCase(), isNot(contains('restore')));
  });
}
