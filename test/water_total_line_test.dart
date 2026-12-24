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
import 'package:lychnion/report/answer_report.dart';
import 'package:lychnion/report/report_sheet.dart';
import 'package:lychnion/ui/answer_card.dart';
import 'package:lychnion/ui/threads.dart';
import 'package:lychnion/ui/water_total_line.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_llm.dart';

void main() {
  final pkg = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');
  final guide = pkg.passages.firstWhere((p) => p.text.contains('1人1日3リットル'));

  final guideTitle = '${guide.source.publisher}「${guide.source.title}」';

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

  for (final (a, label, sum, spoken) in [
    (ja, jaLabel, jaSum, '3リットルかける4人かける3日で、36リットルです。'),
    (en, enLabel, enSum, '3 litres times 4 people times 3 days is 36 litres.'),
  ]) {
    final lang = a().lang;
    final passage = guide.textIn(lang);

    testWidgets('$lang: the sum, the whole passage, its source; no AI text', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      await pump(t, a());
      expect(find.text('$label\n$sum'), findsOneWidget);
      expect(find.text(passage), findsOneWidget);
      expect(find.text(guideTitle), findsOneWidget);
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
      expect(find.text('$label\n$sum'), findsOneWidget);
    });

    testWidgets('$lang: nothing to wait for', (t) async {
      await pump(t, a(''), done: false);
      expect(find.text(passage), findsOneWidget);
      expect(find.byType(AnswerWaiting), findsNothing);
    });

    test('$lang: in a report, the people and days only with the question', () {
      final broken = a('x$answerErrorMark/private/x]');
      expect(waterReport(broken, withQuestion: true), '$label\n$sum\n$passage');
      expect(waterReport(broken, withQuestion: false), '$label\n$passage');
    });

    test('$lang: on a base\'s web page', () {
      final w = webAnswer(a());
      expect(w['calculated'], {'label': label, 'sum': sum});
      expect(w['shown'], passage);
      expect(w['sources'], hasLength(1));
    });
  }

  // The model may have said anything before (an older base, an old save).
  for (final text in ['', '12 L', '資料に答えがありません', '記載はありません [1]。', 'x [9]']) {
    testWidgets('no note about the AI\'s text next to a sum: "$text"', (
      t,
    ) async {
      final a = ja(text)..judgedRelevant = text.isEmpty ? false : null;
      await pump(t, a);
      final l = AppLocalizations.of(t.element(find.byType(AnswerCard)));
      for (final note in [
        l.answerUnchecked,
        l.answerPartlyCovered,
        l.answerNotCovered,
        l.answerRelatedOnly,
      ]) {
        expect(find.text(note), findsNothing, reason: note);
      }
      expect(find.text(l.answerSource(guide.source.publisher)), findsOneWidget);
      final w = webAnswer(a);
      expect(
        [w['grounded'], w['no_source'], w['partly']],
        [true, false, false],
      );
    });
  }

  testWidgets('a report from the card has no AI text', (t) async {
    await pump(t, ja());
    final button = find.text('この回答を報告');
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    final sheet = t.widget<ReportSheet>(find.byType(ReportSheet));
    expect(sheet.textOf(false), '$jaLabel\n${guide.text}');
  });

  test('only the quoted passage is named as the source', () {
    final other = pkg.passages.firstWhere(
      (p) => p.source.title != guide.source.title,
    );
    final a = ja('x [1]')..hits = [Hit(other, 1), Hit(guide, 1)];
    expect(reportSources(a), [guideTitle]);
    final s = (webAnswer(a)['sources']! as List).single as Map;
    expect(s['title'], guide.source.title);
  });

  testWidgets('the sum is copied with its label, on two lines', (t) async {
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
    expect(copied, '$enLabel\n$enSum');
  });

  testWidgets('a passage we translated is marked, with its original', (
    t,
  ) async {
    final p = Passage(1, guide.source, '', guide.text, original: 'Original');
    final a = ja()..hits = [Hit(p, 1)];
    await pump(t, a);
    expect(find.textContaining('公式の訳ではありません'), findsOneWidget);
    final shown = webAnswer(a)['shown']! as String;
    expect(shown, startsWith(guide.text));
    expect(shown, endsWith('公式の訳ではありません）。原文を見る\n\nOriginal'));
  });

  testWidgets('says when the sum is from an unchecked source', (t) async {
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
    expect(webAnswer(a)['some_unchecked'], isTrue);
    await pump(t, a);
    final l = AppLocalizations.of(t.element(find.byType(AnswerCard)));
    expect(
      find.textContaining(l.answerSourcesNotChecked(l.appName)),
      findsOneWidget,
    );
  });

  group('from a base', () {
    GroundedAnswer received(GroundedAnswer sent, {String? asked}) =>
        answerFromWire(
          jsonDecode(jsonEncode(answerToWire(sent))) as Map<String, dynamic>,
          asked: asked,
        );

    test('the phone does the sum, for its own region and question', () {
      expect(jsonEncode(answerToWire(en())), isNot(contains('36')));
      expect(answerToWire(en()).containsKey('region'), isFalse);
      final got = received(en());
      expect(got.waterTotal, isNull, reason: 'the phone sets its own region');
      expect((got..userRegion = 'JP').waterTotal!.total, '36');
      // A base cannot change how many people it is for.
      const q = 'How much water for 5 people for 3 days?';
      final own = received(en(), asked: q)..userRegion = 'JP';
      expect(own.question, q);
      expect(own.waterTotal!.total, '45');
    });

    testWidgets('its caveat stands with the sum', (t) async {
      await pump(
        t,
        en()
          ..answeredBy = 'Shelter'
          ..baseUnchecked = true,
      );
      final l = AppLocalizations.of(t.element(find.byType(AnswerCard)));
      expect(find.text('$enLabel\n$enSum'), findsOneWidget);
      expect(find.text(l.answerBaseUnchecked), findsOneWidget);
    });

    // A phone that does not know this kind of answer, or is in another
    // country, shows the text the base wrote.
    testWidgets('without a sum of its own, a phone shows the text', (t) async {
      final sent = GroundedAnswer('飲料水の備蓄は4人で3日分だとどれくらい？');
      await GroundedAnswerer(FakeLlm(), pkg).answer(sent, () {});
      final got = received(sent)..userRegion = 'US';
      expect(got.waterTotal, isNull);
      await pump(t, got);
      expect(find.textContaining('3 L × 4人 × 3日 = 36 L'), findsOneWidget);
      expect(find.textContaining('1人1日3リットル'), findsOneWidget);
      final l = AppLocalizations.of(t.element(find.byType(AnswerCard)));
      expect(find.text(l.answerUnchecked), findsNothing);
    });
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
        ja()..userRegion = 'JP-28', // only the country is kept
        GroundedAnswer('津波は？')..userRegion = 'JP-28', // no sum: not kept
      ]);
      await s.save();
      final again = ThreadStore();
      await again.load(dir: dir);
      final entries = again.recent.single.entries;
      expect(
        [for (final a in entries) (a.waterTotal?.total, a.userRegion)],
        [('36', 'JP'), (null, null), (null, null), ('36', 'JP'), (null, null)],
      );
    },
  );

  test('worked out once, until the passages change', () {
    final a = ja();
    expect(identical(a.waterTotal, a.waterTotal), isTrue);
    a.hits = [];
    expect(a.waterTotal, isNull);
    expect(a.waterPassage, isNull);
  });

  test('other answers have no such line', () {
    final a = GroundedAnswer('津波は一回だけですか？')
      ..userRegion = 'JP'
      ..hits = [Hit(guide, 1)]
      ..text = '何度も来ます [1]。合計は12リットルです [1]。';
    expect(webAnswer(a).containsKey('calculated'), isFalse);
    expect(waterReport(a, withQuestion: true), isNull);
    expect(webAnswer(a)['shown'], '何度も来ます。合計は12リットルです。');
    expect((ja()..fromGuides = false).waterTotal, isNull);
  });
}
