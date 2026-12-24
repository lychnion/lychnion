import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/app/text_delegates.dart';
import 'package:lychnion/app/theme.dart';
import 'package:lychnion/base/base_protocol.dart';
import 'package:lychnion/base/base_web.dart';
import 'package:lychnion/download/publisher_label.dart' show PublisherCheck;
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion/ui/answer_card.dart';
import 'package:lychnion/ui/threads.dart';
import 'package:lychnion/ui/water_total_line.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final pkg = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');
  final guide = pkg.passages.firstWhere((p) => p.text.contains('1人1日3リットル'));

  const jaLabel = '飲料水の目安（資料の数字からアプリが計算）';
  const jaSum = '3L × 4人 × 3日 = 36L';
  const enLabel =
      "Drinking water, as a guide (calculated by the app from the source's "
      'figure)';
  const enSum = '3 L × 4 people × 3 days = 36 L';

  GroundedAnswer ja([String text = '1人1日3リットルが目安です [1]。合計は12リットルです [1]。']) =>
      GroundedAnswer('4人で3日分の水はどれくらい？', lang: 'ja')
        ..userRegion = 'JP'
        ..hits = [Hit(guide, 1)]
        ..text = text;
  GroundedAnswer en([
    String text = 'A guide is 3 litres per person per day [1]. You need 12 L.',
  ]) =>
      GroundedAnswer(
          'How much water for four people for three days?',
          lang: 'en',
        )
        ..userRegion = 'JP'
        ..hits = [Hit(guide, 1)]
        ..text = text;

  Future<void> pump(
    WidgetTester t,
    GroundedAnswer a, {
    bool done = true,
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    t.view.physicalSize = const Size(320 * 3, 720 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        locale: Locale(a.lang),
        localizationsDelegates: appTextDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: buildTheme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            children: [AnswerCard(answer: a, grounded: true, done: done)],
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
  }

  for (final (a, label, sum, kept, spoken) in [
    (ja, jaLabel, jaSum, '1人1日3リットルが目安です。', '3リットルかける4人かける3日で、36リットルです。'),
    (
      en,
      enLabel,
      enSum,
      'A guide is 3 litres per person per day.',
      '3 litres times 4 people times 3 days is 36 litres.',
    ),
  ]) {
    final lang = a().lang;

    testWidgets('$lang: the app\'s sum, without the AI\'s wrong total', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      await pump(t, a());
      expect(find.text(label), findsOneWidget);
      expect(find.text(sum), findsOneWidget);
      expect(find.text(kept), findsOneWidget);
      expect(find.textContaining('12'), findsNothing);
      expect(find.bySemanticsLabel('$label\n$spoken'), findsOneWidget);
      expect(answerReadyMessage(a()), endsWith('$label $spoken'));
      for (final g in [textContrastGuideline, androidTapTargetGuideline]) {
        await expectLater(t, meetsGuideline(g));
      }
      handle.dispose();
    });

    testWidgets('$lang: text at 3.0 fits a narrow phone, also dark', (t) async {
      await pump(t, a(), scale: 3, brightness: Brightness.dark);
      expect(t.takeException(), isNull);
      expect(find.text(sum), findsOneWidget);
    });

    testWidgets('$lang: there before the AI\'s first word', (t) async {
      await pump(t, a(''), done: false);
      expect(find.text(sum), findsOneWidget);
      expect(find.byType(AnswerWaiting), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('$lang: still waiting until a sentence is complete', (t) async {
      final text = a().text;
      final first = text.indexOf(RegExp(r'[。.]')) + 1;
      await pump(t, a(text.substring(0, 6)), done: false);
      expect(find.text(sum), findsOneWidget);
      expect(find.byType(AnswerWaiting), findsOneWidget);
      await pump(t, a('${text.substring(0, first)} 12'), done: false);
      expect(find.byType(AnswerWaiting), findsNothing);
      expect(find.text(kept), findsOneWidget);
      expect(find.textContaining('12'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    test('$lang: in a report, above the AI\'s text', () {
      expect(reportTextOf(a(), withQuestion: true), '$label\n$sum\n$kept');
      expect(
        reportTextOf(
          a()..text = '$kept$answerErrorMark/private/x]',
          withQuestion: true,
        ),
        '$label\n$sum\n$kept',
      );
      // The people and days are from the question: only sent with it.
      expect(reportTextOf(a(), withQuestion: false), kept);
      expect(reportTextOf(a('12 L.'), withQuestion: false), label);
    });

    test('$lang: on a base\'s web page', () {
      final w = webAnswer(a());
      expect(w['calculated'], {'label': label, 'sum': sum});
      expect(w['shown'], kept);
    });
  }

  testWidgets('copied with the answer, one line each', (t) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await pump(t, en());
    t.state<SelectableRegionState>(find.byType(SelectableRegion).first)
      ..selectAll(SelectionChangedCause.toolbar)
      // ignore: deprecated_member_use
      ..copySelection(SelectionChangedCause.toolbar);
    await t.pump();
    expect(copied, '$enLabel\n$enSum\nA guide is 3 litres per person per day.');
  });

  testWidgets('"no answer" from the AI does not stand next to the sum', (
    t,
  ) async {
    final a = ja('資料に答えがありません');
    await pump(t, a);
    expect(find.text(jaSum), findsOneWidget);
    expect(find.textContaining('資料に答えがありません'), findsNothing);
    expect(find.text('この質問に答える資料は入っていません。'), findsNothing);
    expect(find.textContaining('出典'), findsOneWidget);
    final w = webAnswer(a);
    expect(w['no_source'], isFalse);
    expect(w['grounded'], isTrue);
    expect(w['sources'], hasLength(1));
  });

  test('advice after "no answer" stays', () {
    expect(shownTextOf(ja('資料に答えがありません。水を備えましょう。')), '水を備えましょう。');
  });

  test('the web page notes when the sum is from an unchecked source', () {
    final a = ja('備えましょう。'); // cites nothing
    expect(webAnswer(a)['some_unchecked'], isFalse);
    final p = guide.source;
    final own = Source(
      p.id,
      p.title,
      p.publisher,
      p.url,
      p.licence,
      p.attribution,
      label: const SourceLabel(PublisherCheck.notChecked, name: 'club'),
    );
    a.hits = [Hit(Passage(1, own, '', guide.text), 1)];
    expect(a.waterTotal, isNotNull);
    expect(webAnswer(a)['some_unchecked'], isTrue);
  });

  test('a base sends the same answer as before; the phone does the sum', () {
    final wire = answerToWire(en());
    expect(jsonEncode(wire), isNot(contains('36')));
    expect(wire.containsKey('region'), isFalse);
    final got = answerFromWire(
      jsonDecode(jsonEncode(wire)) as Map<String, dynamic>,
    );
    expect(got.waterTotal, isNull, reason: 'the phone sets its own region');
    expect((got..userRegion = 'JP').waterTotal!.total, '36');
  });

  testWidgets('a base\'s caveat stands with the sum', (t) async {
    await pump(
      t,
      en()
        ..answeredBy = 'Shelter'
        ..baseUnchecked = true,
    );
    final l = AppLocalizations.of(t.element(find.byType(AnswerCard)));
    expect(find.text(enSum), findsOneWidget);
    expect(find.text(l.answerBaseUnchecked), findsOneWidget);
  });

  test(
    'a saved answer keeps the sum; without a region there is none',
    () async {
      final dir = Directory.systemTemp.createTempSync('threads_water_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final s = ThreadStore();
      await s.load(dir: dir);
      s.create().entries.addAll([
        ja(),
        ja()..userRegion = 'US-CA', // the Japanese guide is from abroad there
        ja()..userRegion = null, // saved before the region was kept
      ]);
      await s.save();
      final again = ThreadStore();
      await again.load(dir: dir);
      expect(
        [for (final a in again.recent.single.entries) a.waterTotal?.total],
        ['36', null, null],
      );
      expect(
        dir
            .listSync()
            .whereType<File>()
            .map((f) => f.readAsStringSync())
            .join(),
        isNot(contains('US-CA')),
      );
    },
  );

  test('worked out once, until the passages change', () {
    final a = ja();
    expect(identical(a.waterTotal, a.waterTotal), isTrue);
    expect(identical(shownTextOf(a), shownTextOf(a)), isTrue);
    a.hits = [];
    expect(a.waterTotal, isNull);
  });

  test('other answers have no such line', () {
    final a = GroundedAnswer('津波は一回だけですか？')
      ..hits = [Hit(guide, 1)]
      ..text = '何度も来ます [1]。合計は12リットルです [1]。';
    expect(webAnswer(a).containsKey('calculated'), isFalse);
    expect(reportTextOf(a, withQuestion: false), '何度も来ます。合計は12リットルです。');
    expect(
      (GroundedAnswer(ja().question)..fromGuides = false).waterTotal,
      isNull,
    );
  });
}
