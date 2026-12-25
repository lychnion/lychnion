import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion/ui/announce.dart';
import 'package:lychnion/ui/answer_card.dart';
import 'package:lychnion/app/text_delegates.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('ja'),
  localizationsDelegates: appTextDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

Hit _hit(int id, String sourceId, String title) => Hit(
  Passage(
    id,
    Source(sourceId, title, '首相官邸', 'https://example.org', 'PDL1.0', ''),
    '',
    'text',
  ),
  1,
);

void main() {
  testWidgets('searching: the plain line', (t) async {
    final a = GroundedAnswer('津波は一回だけですか？', lang: 'ja');
    await t.pumpWidget(_app(AnswerWaiting(answer: a)));
    expect(find.text('資料を確認しています…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets(
    'reading: sources once each, time left, and on a slow '
    'phone a base hint',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (t) async {
      final a = GroundedAnswer('津波は一回だけですか？', lang: 'ja')
        ..hits = [
          _hit(1, 'kantei-tsunami', '津波から身を守る'),
          _hit(2, 'kantei-tsunami', '津波から身を守る'),
          _hit(3, 'kantei-jishin', '地震に備えて'),
        ];
      await t.pumpWidget(
        _app(AnswerWaiting(answer: a, expected: const Duration(seconds: 40))),
      );
      // Three passages from two pages: two sources.
      expect(find.text('資料2件を読んでいます…'), findsOneWidget);
      expect(find.text('首相官邸「津波から身を守る」'), findsOneWidget);
      expect(find.text('首相官邸「地震に備えて」'), findsOneWidget);
      expect(find.textContaining('あと約'), findsOneWidget);
      expect(find.text('ベースにつなぐと、数秒で答えます'), findsOneWidget);
    },
  );

  // The note after 10 s is not tested: AnswerWaiting times itself with a
  // real Stopwatch, which t.pump() does not move.
  testWidgets('first answer: no estimate, the bar just moves', (t) async {
    final a = GroundedAnswer('津波は一回だけですか？', lang: 'ja')
      ..hits = [_hit(1, 'kantei-tsunami', '津波から身を守る')];
    await t.pumpWidget(_app(AnswerWaiting(answer: a)));
    expect(find.textContaining('あと約'), findsNothing);
    final bar = t.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, isNull);
  });

  // lychnion/lychnion#5: every language the app has, shown and spoken.
  for (final locale in AppLocalizations.supportedLocales) {
    final lang = locale.languageCode;
    testWidgets('in a base\'s line: how many are ahead ($lang)', (t) async {
      final handle = t.ensureSemantics();
      final l = lookupAppLocalizations(locale);
      final a = GroundedAnswer('津波は一回だけですか？', lang: lang)
        ..answeredBy = 'Test base';
      final texts = <String>{};
      for (final ahead in [3, 1]) {
        a.aheadInLine = ahead;
        await t.pumpWidget(
          MaterialApp(
            key: ValueKey(ahead),
            locale: locale,
            localizationsDelegates: appTextDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: AnswerWaiting(answer: a)),
          ),
        );
        expect(find.text(l.answerPlace(ahead)), findsOneWidget);
        expect(find.bySemanticsLabel(l.answerPlace(ahead)), findsOneWidget);
        expect(l.answerPlace(ahead), contains('$ahead'));
        expect(answerPlaceMessage(a), l.answerPlace(ahead));
        texts.add(l.answerPlace(ahead));
      }
      expect(texts, hasLength(2));
      // Its turn: the plain line again, without a new widget.
      a.aheadInLine = 0;
      await t.pump(const Duration(seconds: 1));
      expect(find.text(l.answerLooking), findsOneWidget);
      expect(answerPlaceMessage(a), l.answerLooking);
      handle.dispose();
    });
  }

  test('the texts as people read them', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ja = lookupAppLocalizations(const Locale('ja'));
    expect(en.answerPlace(3), '3 people ahead of you');
    expect(en.answerPlace(1), '1 person ahead of you');
    expect(ja.answerPlace(3), '順番待ち：あと3人');
  });

  test('spoken: the first place, then not too often, its turn at once', () {
    Duration s(int n) => Duration(seconds: n);
    final teller = PlaceTeller();
    expect(teller.due(5, s(2)), isTrue);
    expect(teller.due(5, s(4)), isFalse);
    expect(teller.due(4, s(6)), isFalse);
    // Still 4 when enough time has passed: said then.
    expect(teller.due(4, s(12)), isTrue);
    expect(teller.due(0, s(14)), isTrue);
    expect(teller.due(0, s(30)), isFalse);
    // Answered at once: nothing about a line.
    expect(PlaceTeller().due(0, s(2)), isFalse);
  });
}
