// Finding bases on the local Wi-Fi (docs/distribution.md, step 5e).
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/app/settings.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion/base/base_discovery.dart';
import 'package:lychnion/base/base_link.dart';
import 'package:lychnion/base/base_panel.dart';
import 'package:lychnion/app/text_delegates.dart';

/// Lists [bases] at once, without the network.
class _FakeFinder extends BaseFinder {
  _FakeFinder(this.bases);
  final List<BaseLink> bases;
  @override
  Future<void> start() async => found.value = bases;
  @override
  Future<void> stop() async {}
}

void main() {
  final key = 'A' * 43;

  group('an announcement', () {
    BaseLink? link(
      List<String> addresses, {
      int port = 8642,
      Map<String, String> attributes = const {},
    }) => baseLinkFrom(
      addresses: addresses,
      port: port,
      attributes: attributes,
      serviceName: 'Base',
    );

    test('gives the first private IPv4 address and the name', () {
      final l = link(
        [
          'fe80::1',
          '127.0.0.1',
          '169.254.3.4',
          '8.8.8.8',
          '192.168.1.20',
          '10.0.0.2',
        ],
        attributes: {'name': '中央小学校', 'key': key},
      )!;
      expect(l.url, 'http://192.168.1.20:8642');
      expect(l.name, '中央小学校');
      // An announced key is not checked in person: not kept.
      expect(l.key, isNull);
      expect(link(['172.20.10.2'])!.url, 'http://172.20.10.2:8642');
      expect(link(['100.64.0.5'])!.url, 'http://100.64.0.5:8642');
    });

    test('without a usable address or port it is left out', () {
      expect(link(['fe80::1', '2001:db8::1']), isNull);
      expect(link(['8.8.8.8', '0.0.0.0', '255.255.255.255']), isNull);
      expect(link(['172.32.0.1', '192.169.0.1']), isNull);
      expect(link(['not an address']), isNull);
      expect(link(['192.168.1.20'], port: 0), isNull);
      expect(link(['192.168.1.20'], port: 70000), isNull);
    });

    test('the name is cleaned', () {
      final l = link(
        ['192.168.1.20'],
        attributes: {'name': '\u202eevil\u0000 base'},
      )!;
      expect(l.name, 'evil base');
      // No name in the announcement: the service name.
      expect(link(['192.168.1.20'])!.name, 'Base');
    });
  });

  test('what a base announces fits the DNS limits', () {
    final long = '避難所' * 30;
    expect(utf8.encode(instanceName(long)).length, lessThanOrEqualTo(63));
    expect(instanceName('  '), 'Lychnion');
    final a = baseAttributes(name: long, key: key);
    expect(a['name']!.runes.length, 60);
    expect(a['key'], key);
    expect(baseAttributes(name: 'x', key: 'bad').containsKey('key'), isFalse);
  });

  testWidgets('a phone picks a base found on the Wi-Fi, after a question', (
    t,
  ) async {
    final settings = AppSettings();
    const base = BaseLink('http://192.168.1.20:8642', name: 'Central school');
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appTextDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListenableBuilder(
            listenable: settings,
            builder: (_, _) => BaseSettingsTile(
              settings: settings,
              newFinder: () => _FakeFinder([base]),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byType(ListTile));
    await t.pumpAndSettle();
    expect(find.text('Bases on this Wi-Fi'), findsOneWidget);
    await t.tap(find.text('Central school'));
    await t.pumpAndSettle();
    // Asks first, as for a QR code.
    expect(find.textContaining('Central school'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    expect(settings.baseUrl, base.url);
    expect(settings.baseName, 'Central school');
    // Its facts are trusted only after its QR code is scanned and its
    // code compared (#63).
    expect(settings.baseKey, isNull);
    expect(find.textContaining('compare its code'), findsOneWidget);
  });

  group('on a narrow phone', () {
    Future<void> open(
      WidgetTester t,
      String lang, {
      double scale = 1,
      List<BaseLink> bases = const [],
    }) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          locale: Locale(lang),
          localizationsDelegates: appTextDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: BaseSettingsTile(
              settings: AppSettings(),
              newFinder: () => _FakeFinder(bases),
            ),
          ),
        ),
      );
      await t.tap(find.byType(ListTile));
      // Not pumpAndSettle: the spinner turns while no base is found.
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    const base = BaseLink('http://192.168.1.20:8642', name: '中央小学校');
    for (final (lang, body, trust) in [
      (
        'ja',
        'ベース（192.168.1.20:8642）が質問に答え、最新の情報を共有します。'
            'ベースの画面に同じ名前とアドレスが表示されているか、確かめてください。',
        'お知らせを信頼するには、ベースの QR コードを読み取り、コードを見比べてください。',
      ),
      (
        'en',
        'The base (192.168.1.20:8642) will answer your questions and share '
            "current information. Check that the base's screen shows this "
            'name and address.',
        "To trust its notices, scan the base's QR code and compare its code.",
      ),
    ]) {
      testWidgets('a found base asks with its own text ($lang)', (t) async {
        await open(t, lang, bases: [base]);
        await t.tap(find.text('中央小学校'));
        await t.pumpAndSettle();
        expect(find.text(body), findsOneWidget);
        expect(find.text(trust), findsOneWidget);
        // The text for a scanned code or a link.
        expect(find.textContaining('読み取ってください'), findsNothing);
        expect(find.textContaining('Only connect to a base'), findsNothing);
        // No code is known yet, so there is nothing to tick.
        expect(find.byType(Checkbox), findsNothing);
      });
    }

    for (final lang in ['ja', 'en']) {
      for (final scale in [1.0, 2.0, 3.0]) {
        testWidgets('the address hint is not cut off ($lang, text x$scale)', (
          t,
        ) async {
          await open(t, lang, scale: scale);
          final hint = lookupAppLocalizations(Locale(lang)).baseAddressHelper;
          final text = t.renderObject<RenderParagraph>(find.text(hint));
          expect(text.didExceedMaxLines, isFalse);
          expect(t.takeException(), isNull);
        });
      }
    }
  });
}
