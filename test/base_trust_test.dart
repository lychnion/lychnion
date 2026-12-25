// Trusting a base's notices in person (lychnion/lychnion#63): a link only
// connects, the user compares the key's code to trust its notices, and
// trusted bases are listed in Settings, where they can be removed.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/app/settings.dart';
import 'package:lychnion/app/text_delegates.dart';
import 'package:lychnion/base/base_checks.dart';
import 'package:lychnion/base/base_key_code.dart';
import 'package:lychnion/base/base_link.dart';
import 'package:lychnion/base/base_panel.dart';
import 'package:lychnion/base/base_trust.dart';
import 'package:lychnion/facts/fact.dart';
import 'package:lychnion/facts/fact_store.dart';
import 'package:lychnion/facts/signing.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

const _url = 'http://192.168.1.20:8642';

Widget _app(Widget child, {String lang = 'en', double scale = 1}) =>
    MaterialApp(
      locale: Locale(lang),
      localizationsDelegates: appTextDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(body: child),
    );

/// A button that opens [confirmBase] for [link] and keeps the answer.
class _Asker extends StatelessWidget {
  const _Asker(this.link, this.onAnswer, {this.found = false});

  final BaseLink link;
  final bool found;
  final void Function(BaseConsent?) onAnswer;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () async =>
        onAnswer(await confirmBase(context, link, found: found)),
    child: const Text('open'),
  );
}

void main() {
  late FactSigner base;
  final now = DateTime.utc(2026, 11, 20, 6);

  setUpAll(() async => base = await FactSigner.generate());

  Fact status(String value) => Fact(
    kind: FactKind.shelterStatus,
    subject: '34.73,135.34',
    value: value,
    observedAt: now.subtract(const Duration(minutes: 5)),
    expiresAt: now.add(const Duration(hours: 3)),
    sourceType: SourceType.official,
  );

  group('the connect dialog', () {
    Future<List<BaseConsent?>> ask(
      WidgetTester t,
      BaseLink link,
      Future<void> Function() act,
    ) async {
      final answers = <BaseConsent?>[];
      await t.pumpWidget(_app(_Asker(link, answers.add)));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await act();
      await t.pumpAndSettle();
      return answers;
    }

    testWidgets('a link with a key shows its code; connecting alone does '
        'not trust it', (t) async {
      final link = BaseLink(_url, name: 'Hall', key: base.publicKeyText);
      final answers = await ask(t, link, () async {
        expect(find.text(baseKeyCode(base.publicKeyText)!), findsOneWidget);
        await t.tap(find.widgetWithText(FilledButton, 'Connect'));
      });
      expect(answers.single, (trust: false));
    });

    testWidgets('ticking that the code matches trusts it', (t) async {
      final link = BaseLink(_url, name: 'Hall', key: base.publicKeyText);
      final answers = await ask(t, link, () async {
        await t.tap(find.byType(Checkbox));
        await t.pump();
        await t.tap(find.widgetWithText(FilledButton, 'Connect'));
      });
      expect(answers.single, (trust: true));
    });

    testWidgets('cancel answers null', (t) async {
      final link = BaseLink(_url, name: 'Hall', key: base.publicKeyText);
      final answers = await ask(
        t,
        link,
        () => t.tap(find.widgetWithText(TextButton, 'Cancel')),
      );
      expect(answers.single, isNull);
    });

    testWidgets('a link without a key has nothing to compare', (t) async {
      const link = BaseLink(_url, name: 'Hall');
      final answers = await ask(t, link, () async {
        expect(find.byType(Checkbox), findsNothing);
        await t.tap(find.widgetWithText(FilledButton, 'Connect'));
      });
      expect(answers.single, (trust: false));
    });

    for (final (lang, body, foundOnly) in [
      (
        'ja',
        'ベース（192.168.1.20:8642）が質問に答え、最新の情報を共有します。'
            'いま居る場所のコードだけを読み取ってください。',
        '同じ名前とアドレス',
      ),
      (
        'en',
        'The base (192.168.1.20:8642) will answer your questions and share '
            'current information. Only connect to a base where you are.',
        'this name and address',
      ),
    ]) {
      testWidgets('a scanned code or a link keeps its own text ($lang)', (
        t,
      ) async {
        final link = BaseLink(_url, name: 'Hall', key: base.publicKeyText);
        await t.pumpWidget(_app(_Asker(link, (_) {}), lang: lang));
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        expect(find.text(body), findsOneWidget);
        expect(find.textContaining(foundOnly), findsNothing);
      });
    }

    // The title is long with a long name or large text: it must not push
    // the text or the buttons off a small screen.
    for (final lang in ['ja', 'en']) {
      for (final found in [true, false]) {
        for (final (scale, name) in [
          (1.3, '中央小学校体育館避難所' * 5),
          (3.0, '中央小学校'),
        ]) {
          testWidgets('fits a small screen ($lang, '
              '${found ? 'found' : 'link'}, text x$scale)', (t) async {
            t.view.physicalSize = const Size(320, 640);
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.reset);
            final l = lookupAppLocalizations(Locale(lang));
            // A found base has no key.
            final link = BaseLink(
              _url,
              name: name,
              key: found ? null : base.publicKeyText,
            );
            final answers = <BaseConsent?>[];
            await t.pumpWidget(
              _app(
                _Asker(link, answers.add, found: found),
                lang: lang,
                scale: scale,
              ),
            );

            await t.tap(find.text('open'));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
            const address = '192.168.1.20:8642';
            final body = find.text(
              found
                  ? l.baseConnectFoundBody(address)
                  : l.baseConnectBody(address),
            );
            await Scrollable.ensureVisible(t.element(body), alignment: 0.5);
            await t.pumpAndSettle();
            expect(body.hitTestable(), findsOneWidget);
            await t.tap(
              find.widgetWithText(FilledButton, l.baseConnect).hitTestable(),
            );
            await t.pumpAndSettle();

            await t.tap(find.text('open'));
            await t.pumpAndSettle();
            await t.tap(
              find.widgetWithText(TextButton, l.cancel).hitTestable(),
            );
            await t.pumpAndSettle();
            expect(answers, [(trust: false), null]);
          });
        }
      }
    }
  });

  testWidgets('a pinned key that is not trusted is compared only after a '
      'scan, not in Settings', (t) async {
    final settings = AppSettings();
    final facts = FactStore(clock: () => now, trust: TrustList());
    await t.runAsync(
      () => settings.setBase(_url, name: 'Hall', key: base.publicKeyText),
    );
    await t.pumpWidget(
      _app(BaseSettingsTile(settings: settings, facts: facts)),
    );
    expect(find.textContaining("scan the base's QR code"), findsOneWidget);
    await t.tap(find.byType(ListTile));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(facts.trust!.trustsKey(base.publicKeyText), isFalse);
  });

  testWidgets('trusted bases are listed and can be removed; the own key is '
      'not listed', (t) async {
    final trust = TrustList(clock: () => now);
    final facts = FactStore(clock: () => now, trust: trust);
    final settings = AppSettings();
    await t.runAsync(() async {
      final own = await FactSigner.generate();
      await trust.add(
        own.publicKeyText,
        'This computer',
        kind: TrustedKeyKind.own,
      );
      await trustBaseKey(base.publicKeyText, name: 'Hall', facts: facts);
      await facts.addAll([await base.sign(status('full'))]);
      await settings.setBase(_url, name: 'Hall', key: base.publicKeyText);
    });
    expect(facts.all.single.verified, isTrue);

    await t.pumpWidget(
      _app(TrustedBasesList(facts: facts, settings: settings)),
    );
    expect(find.text('Hall'), findsOneWidget);
    expect(find.text('This computer'), findsNothing);
    expect(
      find.textContaining(baseKeyCode(base.publicKeyText)!),
      findsOneWidget,
    );
    expect(find.textContaining('Code compared on'), findsOneWidget);
    expect(find.textContaining('show as unconfirmed'), findsNothing);

    // Cancel keeps it.
    await t.tap(find.byTooltip('Remove this base'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(TextButton, 'Cancel'));
    await t.pumpAndSettle();
    expect(trust.trustsKey(base.publicKeyText), isTrue);

    await t.tap(find.byTooltip('Remove this base'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Remove this base'));
    await t.pumpAndSettle();
    expect(trust.trustsKey(base.publicKeyText), isFalse);
    expect(facts.all, isEmpty);
    expect(settings.baseUrl, isNull);
    // The list is empty now and shows nothing.
    expect(find.text('Trusted bases'), findsNothing);
  });

  for (final lang in ['ja', 'en']) {
    testWidgets('the list reminds before the end and after it, on a small '
        'screen with large text ($lang)', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var time = now;
      final trust = TrustList(clock: () => time);
      final facts = FactStore(clock: () => time, trust: trust);
      await t.runAsync(
        () => trustBaseKey(base.publicKeyText, name: 'Hall', facts: facts),
      );
      final l = lookupAppLocalizations(Locale(lang));
      Future<String> shown() async {
        await t.pumpWidget(
          _app(
            SingleChildScrollView(
              key: UniqueKey(),
              child: TrustedBasesList(facts: facts, settings: AppSettings()),
            ),
            lang: lang,
            scale: 2,
          ),
        );
        expect(t.takeException(), isNull);
        return t.widgetList<Text>(find.byType(Text)).map((w) => w.data).join();
      }

      final unconfirmed = lang == 'ja' ? '「未確認」' : 'show as unconfirmed';
      expect(await shown(), isNot(contains(unconfirmed)));
      time = now.add(const Duration(days: 28));
      expect(await shown(), contains(unconfirmed));
      expect(await shown(), isNot(contains(l.baseTrustEnded('Hall'))));
      time = now.add(const Duration(days: 30));
      expect(await shown(), contains(l.baseTrustEnded('Hall')));
      // Still there to remove.
      expect(find.byTooltip(l.baseRemove), findsOneWidget);
    });
  }

  testWidgets('a notice about bases goes away by itself; its button opens '
      'Settings once', (t) async {
    var opened = 0;
    await t.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showBaseNotice(context, 'Remember', onSettings: () => opened++),
            child: const Text('show'),
          ),
        ),
      ),
    );
    await t.tap(find.text('show'));
    await t.pumpAndSettle();
    expect(find.text('Remember'), findsOneWidget);
    await t.pump(const Duration(seconds: 16));
    await t.pumpAndSettle();
    expect(find.text('Remember'), findsNothing);

    await t.tap(find.text('show'));
    await t.pumpAndSettle();
    await t.tap(find.text('Settings'));
    await t.pumpAndSettle();
    expect(opened, 1);

    // Not again on top of Settings.
    await t.tap(find.text('show'));
    await t.pumpAndSettle();
    unawaited(
      Navigator.of(t.element(find.text('show'))).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: settingsRoute),
          builder: (_) => const Scaffold(body: Text('page')),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Settings'));
    await t.pumpAndSettle();
    expect(opened, 1);
    expect(find.text('page'), findsOneWidget);
  });
}
