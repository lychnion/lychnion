// Trust in a base ends 30 days after its code was compared
// (lychnion/lychnion#120).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/app/settings.dart';
import 'package:lychnion/base/base_checks.dart';
import 'package:lychnion/facts/fact.dart';
import 'package:lychnion/facts/fact_store.dart';
import 'package:lychnion/facts/signing.dart';

void main() {
  final start = DateTime.utc(2026, 12, 25, 6);
  const day = Duration(days: 1);
  late DateTime now;
  late FactSigner base;
  late Directory dir;

  setUpAll(() async => base = await FactSigner.generate());
  setUp(() async {
    now = start;
    dir = await Directory.systemTemp.createTemp('trust');
  });
  tearDown(() => dir.delete(recursive: true));

  File file() => File('${dir.path}/trusted_keys.json');
  Future<TrustList> open() async {
    final t = TrustList(clock: () => now);
    await t.load(file());
    return t;
  }

  Fact full() => Fact(
    kind: FactKind.shelterStatus,
    subject: '34.73,135.34',
    value: 'full',
    observedAt: now.subtract(const Duration(minutes: 5)),
    expiresAt: now.add(const Duration(hours: 24)),
    sourceType: SourceType.official,
  );

  bool trusted(TrustList t) => t.trustsKey(base.publicKeyText);

  test('trust ends on day 30, and the base stays listed', () async {
    final t = await open();
    final id = (await t.add(base.publicKeyText, 'Hall'))!;
    now = start.add(day * 30 - const Duration(seconds: 1));
    expect(trusted(t), isTrue);
    expect(t.trusts(id), isTrue);
    now = start.add(day * 30);
    expect(trusted(t), isFalse);
    expect(t.trusts(id), isFalse);
    expect(await t.verify(await base.sign(full())), isFalse);
    expect(t.keysOf(TrustedKeyKind.base).single.ended, isTrue);
  });

  test('only comparing again starts it anew', () async {
    final t = await open();
    final facts = FactStore(clock: () => now, trust: t);
    await trustBaseKey(base.publicKeyText, name: 'Hall', facts: facts);
    now = start.add(day * 29);
    // Being connected and getting notices does not.
    await facts.addAll([await base.sign(full())]);
    checkBaseKey(
      {'key': base.publicKeyText},
      pinned: base.publicKeyText,
      trust: t,
    );
    now = start.add(day * 30);
    expect(trusted(t), isFalse);
    await trustBaseKey(base.publicKeyText, name: 'Hall', facts: facts);
    now = start.add(day * 59);
    expect(trusted(t), isTrue);
  });

  test('while the app is open, its facts become unconfirmed', () async {
    final t = await open();
    final facts = FactStore(clock: () => now, trust: t);
    await facts.load(dir: dir);
    await trustBaseKey(base.publicKeyText, name: 'Hall', facts: facts);
    now = start.add(day * 30 - const Duration(minutes: 1));
    await facts.addAll([await base.sign(full())]);
    await facts.endTrust();
    expect(facts.all.single.verified, isTrue);
    now = start.add(day * 30);
    var told = 0;
    facts.addListener(() => told++);
    await facts.endTrust();
    expect(facts.all.single.verified, isFalse);
    expect(told, 1);
    // Also after a restart.
    final again = FactStore(clock: () => now, trust: await open());
    await again.load(dir: dir);
    expect(again.all.single.verified, isFalse);
  });

  test('facts saved as official are unconfirmed when the app starts after '
      'the end', () async {
    final facts = FactStore(clock: () => now, trust: await open());
    await facts.load(dir: dir);
    await trustBaseKey(base.publicKeyText, name: 'Hall', facts: facts);
    now = start.add(day * 30 - const Duration(hours: 1));
    await facts.addAll([await base.sign(full())]);
    now = start.add(day * 30 + const Duration(hours: 1));
    final again = FactStore(clock: () => now, trust: await open());
    await again.load(dir: dir);
    expect(again.all.single.verified, isFalse);
  });

  test('an ended base stays ended when the clock goes back', () async {
    final t = await open();
    await t.add(base.publicKeyText, 'Hall');
    now = start.add(day * 31);
    await t.endDue();
    now = start.add(day * 2);
    expect(trusted(t), isFalse);
    expect(trusted(await open()), isFalse);
  });

  test('a comparison made with a clock far ahead has ended; comparing again '
      'with the right clock works', () async {
    now = start.add(day * 365);
    final t = await open();
    await t.add(base.publicKeyText, 'Hall');
    expect(trusted(t), isTrue);
    now = start;
    expect(trusted(t), isFalse);
    await t.endDue();
    await t.add(base.publicKeyText, 'Hall');
    expect(trusted(t), isTrue);
    now = start.add(day * 29);
    expect(trusted(t), isTrue);
  });

  test('a small correction of the clock does not end it', () async {
    final t = await open();
    await t.add(base.publicKeyText, 'Hall');
    now = start.subtract(const Duration(hours: 2));
    expect(trusted(t), isTrue);
  });

  test("the device's own key does not end", () async {
    final t = await open();
    await t.add(base.publicKeyText, 'Me', kind: TrustedKeyKind.own);
    now = start.add(day * 1000);
    await t.endDue();
    expect(trusted(t), isTrue);
    expect(trusted(await open()), isTrue);
  });

  test('a base from an older app gets 30 days from the update, once', () async {
    final t = await open();
    await t.add(base.publicKeyText, 'Hall');
    final j = jsonDecode(file().readAsStringSync()) as Map;
    for (final e in (j['keys'] as Map).values) {
      (e as Map).remove('compared');
    }
    file().writeAsStringSync(jsonEncode(j));
    expect(trusted(await open()), isTrue);
    now = start.add(day * 20);
    expect(trusted(await open()), isTrue);
    now = start.add(day * 30);
    expect(trusted(await open()), isFalse);
  });

  test('a date that cannot be read counts as ended', () async {
    final t = await open();
    await t.add(base.publicKeyText, 'Hall');
    for (final bad in ['soon', 5]) {
      final j = jsonDecode(file().readAsStringSync()) as Map;
      ((j['keys'] as Map).values.single as Map)['compared'] = bad;
      file().writeAsStringSync(jsonEncode(j));
      final again = await open();
      expect(trusted(again), isFalse);
      expect(again.keysOf(TrustedKeyKind.base).single.name, 'Hall');
    }
  });

  test('the reminder starts 3 days before the end', () async {
    final t = await open();
    expect(t.endsSoon(base.publicKeyText), isNull);
    await t.add(base.publicKeyText, 'Hall');
    now = start.add(day * 27 - const Duration(seconds: 1));
    expect(t.endsSoon(base.publicKeyText), isNull);
    now = start.add(day * 27);
    expect(t.endsSoon(base.publicKeyText), start.add(day * 30));
    expect(t.endsSoon('${base.publicKeyText}='), start.add(day * 30));
    now = start.add(day * 30);
    expect(t.endsSoon(base.publicKeyText), isNull);
    expect(t.endsSoon(null), isNull);
  });

  test('scanning asks again only when trust is over or ends soon', () async {
    final t = await open();
    expect(t.asksToCompare(base.publicKeyText), isTrue);
    await t.add(base.publicKeyText, 'Hall');
    expect(t.asksToCompare(base.publicKeyText), isFalse);
    now = start.add(day * 27);
    expect(t.asksToCompare(base.publicKeyText), isTrue);
    now = start.add(day * 31);
    expect(t.asksToCompare(base.publicKeyText), isTrue);
  });

  test('the other bases still trusted: not this one, nor ended ones', () async {
    final t = await open();
    await t.add(base.publicKeyText, 'Hall');
    final other = await FactSigner.generate();
    now = start.add(day * 10);
    await t.add(other.publicKeyText, 'Hall');
    expect(
      t.basesBesides(other.publicKeyText).single.keyText,
      base.publicKeyText,
    );
    now = start.add(day * 30);
    expect(t.basesBesides(other.publicKeyText), isEmpty);
  });

  test("the device's own key does not turn into a base's", () async {
    final t = await open();
    await t.add(base.publicKeyText, 'Me', kind: TrustedKeyKind.own);
    expect(await t.add(base.publicKeyText, 'Hall'), isNotNull);
    expect(t.keysOf(TrustedKeyKind.base), isEmpty);
    expect(t.keysOf(TrustedKeyKind.own).single.name, 'Me');
  });

  test('a removal that cannot be saved leaves the base listed, not '
      'trusted, to try again', () async {
    final t = await open();
    final facts = FactStore(clock: () => now, trust: t);
    await trustBaseKey(base.publicKeyText, name: 'Hall', facts: facts);
    await facts.addAll([await base.sign(full())]);
    // A folder in place of the file: it cannot be written.
    final saved = file().readAsStringSync();
    file().deleteSync();
    final blocked = Directory(file().path)..createSync();
    Future<void> remove() => removeBase(
      t.keysOf(TrustedKeyKind.base).single,
      facts: facts,
      settings: AppSettings(),
    );
    await expectLater(remove(), throwsA(isA<FileSystemException>()));
    expect(trusted(t), isFalse);
    expect(facts.all, isEmpty);
    expect(t.keysOf(TrustedKeyKind.base).single.ended, isTrue);

    blocked.deleteSync();
    file().writeAsStringSync(saved);
    await remove();
    expect(t.keysOf(TrustedKeyKind.base), isEmpty);
    expect((await open()).keysOf(TrustedKeyKind.base), isEmpty);
  });
}
