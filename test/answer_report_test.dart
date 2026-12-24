import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/app/text_delegates.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/knowledge/retriever.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion/report/answer_report.dart';
import 'package:lychnion/report/report_sheet.dart';
import 'package:lychnion/ui/answer_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart' as pi;

void main() {
  final src = Source('s', 'Tsunami', 'Kantei', 'https://example.org', '', '');
  GroundedAnswer answer() =>
      GroundedAnswer('Is one wave all? I live in Nishinomiya.', lang: 'en')
        ..hits = [
          Hit(Passage(1, src, 'h', 'Waves come again.'), 1),
          Hit(Passage(2, src, 'h', 'Stay up high.'), 1),
        ]
        ..text = 'One wave only [1].';

  const report = AnswerReport(
    reason: ReportReason.wrong,
    answer: 'One wave only.',
    lang: 'en',
    fromBase: false,
  );

  setUp(
    () => pi.PackageInfo.setMockInitialValues(
      appName: 'Lychnion',
      packageName: 'com.lychnion.app',
      version: '0.1.0',
      buildNumber: '7',
      buildSignature: '',
    ),
  );

  group('what is sent', () {
    test('no question and no comment unless given', () {
      expect(report.toJson(app: '0.1.0+7'), {
        'reason': 'wrong',
        'answer': 'One wave only.',
        'lang': 'en',
        'app': '0.1.0+7',
        'platform': 'android',
        'answeredBy': 'device',
      });
    });

    test('long texts are cut to the relay\'s limits, not inside a sign', () {
      final j = AnswerReport(
        reason: ReportReason.other,
        answer: '😀' * 8001,
        lang: 'ja',
        fromBase: true,
        question: 'q' * 3000,
        comment: 'c' * 3000,
        sources: ['s' * 3000],
      ).toJson(app: '1');
      expect(j['answer']!.runes.length, 8000);
      expect(j['answer'], endsWith('😀'));
      expect(j['question'], hasLength(2000));
      expect(j['comment'], hasLength(1000));
      expect(j['sources'], hasLength(2000));
      expect(j['answeredBy'], 'base');
    });

    test('a language code from a base is checked', () {
      String? lang(String l) => AnswerReport(
        reason: ReportReason.other,
        answer: 'a',
        lang: l,
        fromBase: true,
      ).toJson(app: '1')['lang'];
      expect(lang('zh-Hans'), 'zh-Hans');
      expect(lang('My name is long'), 'other');
      expect(lang(''), 'other');
    });

    test('each source once', () {
      expect(reportSources(answer()), ['Kantei「Tsunami」']);
    });
  });

  group('sending', () {
    // The test binding answers every HttpClient with 400; use a real one.
    Future<ReportResult> send(Uri to, {Duration? limit}) =>
        HttpOverrides.runWithHttpOverrides(
          () => sendAnswerReport(
            report,
            to: to,
            limit: limit ?? const Duration(seconds: 5),
          ),
          _RealHttp(),
        );

    Future<(ReportResult, List<String>)> against(int status) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final got = <String>[];
      server.listen((r) async {
        got
          ..add('${r.method} ${r.uri.path} ${r.headers.contentType?.mimeType}')
          ..add(await utf8.decodeStream(r));
        r.response.statusCode = status;
        if (status == 302) r.response.headers.set('location', '/login');
        await r.response.close();
      });
      final result = await send(
        Uri.parse('http://127.0.0.1:${server.port}/v1/answer'),
      );
      await server.close(force: true);
      return (result, got);
    }

    test('posts JSON; 204 means sent', () async {
      final (result, got) = await against(204);
      expect(result, ReportResult.sent);
      expect(got.first, 'POST /v1/answer application/json');
      expect(jsonDecode(got.last), report.toJson(app: '0.1.0+7'));
    });

    test('a Wi-Fi sign-in page or an error is not "sent"', () async {
      for (final status in [200, 302, 400, 429, 502]) {
        final (result, got) = await against(status);
        expect(result, ReportResult.refused, reason: '$status');
        expect(got, hasLength(2), reason: 'no redirect followed');
      }
    });

    test('nobody listening: offline', () async {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = s.port;
      await s.close();
      expect(
        await send(Uri.parse('http://127.0.0.1:$port/v1/answer')),
        ReportResult.offline,
      );
    });

    test('no secure connection: nothing was sent', () async {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      s.listen((c) async {
        c.write('HTTP/1.1 200 OK\r\n\r\n');
        await c.close();
      });
      expect(
        await send(Uri.parse('https://127.0.0.1:${s.port}/v1/answer')),
        ReportResult.offline,
      );
      await s.close();
    });

    test('no answer in time: not certain, so not "sent"', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((_) {});
      expect(
        await send(
          Uri.parse('http://127.0.0.1:${server.port}/v1/answer'),
          limit: const Duration(milliseconds: 300),
        ),
        ReportResult.failed,
      );
      await server.close(force: true);
    });

    test('never in clear text to another host; the relay is https', () async {
      expect(
        await send(Uri.parse('http://192.0.2.1/v1/answer')),
        ReportResult.refused,
      );
      expect(Uri.parse(reportUrl).scheme, 'https');
    });
  });

  group('the sheet', () {
    Widget app(Widget home) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appTextDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

    Future<List<AnswerReport>> open(
      WidgetTester t,
      List<ReportResult> results,
    ) async {
      t.view.physicalSize = const Size(1080, 4800);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final sent = <AnswerReport>[];
      await t.pumpWidget(
        app(
          Scaffold(
            body: ReportSheet(
              answer: answer(),
              textOf: (_) => 'One wave only.',
              send: (r) async {
                sent.add(r);
                return results.removeAt(0);
              },
            ),
          ),
        ),
      );
      return sent;
    }

    testWidgets('needs a reason; the question stays out by default', (t) async {
      final sent = await open(t, [ReportResult.sent]);
      await t.tap(find.text('Send'));
      await t.pump();
      expect(sent, isEmpty);
      expect(find.textContaining('Nishinomiya'), findsNothing);
      expect(find.text('One wave only.'), findsOneWidget);
      expect(find.text('Kantei「Tsunami」'), findsOneWidget);

      await t.tap(find.text('Wrong or dangerous advice'));
      await t.pump();
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(sent.single.reason, ReportReason.wrong);
      expect(sent.single.question, isNull);
      expect(sent.single.answer, 'One wave only.');
      expect(find.textContaining('Thank you'), findsOneWidget);
      expect(find.text('Send'), findsNothing);
    });

    testWidgets('an included question is shown before it is sent', (t) async {
      final sent = await open(t, [ReportResult.sent]);
      await t.tap(find.text('Include my question'));
      await t.pump();
      expect(find.textContaining('Nishinomiya'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Not true');
      await t.tap(find.text('Something else'));
      await t.pump();
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(sent.single.question, contains('Nishinomiya'));
      expect(sent.single.comment, 'Not true');
    });

    testWidgets('after a failure the report can be sent again', (t) async {
      final sent = await open(t, [ReportResult.offline, ReportResult.sent]);
      await t.enterText(find.byType(TextField), 'Not true');
      await t.tap(find.text('Harmful or offensive'));
      await t.pump();
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(find.textContaining('Could not connect'), findsOneWidget);
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(sent, hasLength(2));
      expect(sent.last.comment, 'Not true');
      expect(find.textContaining('Thank you'), findsOneWidget);
    });

    testWidgets('what comes from the question goes only with it', (t) async {
      final sent = <AnswerReport>[];
      t.view.physicalSize = const Size(1080, 4800);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        app(
          Scaffold(
            body: ReportSheet(
              answer: answer(),
              textOf: (q) => q ? '36 L. Store it.' : 'Store it.',
              send: (r) async {
                sent.add(r);
                return ReportResult.offline;
              },
            ),
          ),
        ),
      );
      await t.tap(find.text('Wrong or dangerous advice'));
      await t.pump();
      expect(find.text('Store it.'), findsOneWidget);
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch));
      await t.pump();
      expect(find.text('36 L. Store it.'), findsOneWidget);
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(
        [for (final r in sent) r.answer],
        ['Store it.', '36 L. Store it.'],
      );
    });

    testWidgets('closing while sending says it may still arrive', (t) async {
      final pending = Completer<ReportResult>();
      var calls = 0;
      await t.pumpWidget(
        app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ReportSheet(
                    answer: answer()..answeredBy = 'Shelter',
                    textOf: (_) => 'One wave only.',
                    send: (r) {
                      calls++;
                      expect(r.fromBase, isTrue);
                      return pending.future;
                    },
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.text('Something else'));
      await t.pump();
      await t.ensureVisible(find.text('Send'));
      await t.pumpAndSettle();
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(find.textContaining('may still arrive'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      await t.ensureVisible(find.text('Sending…'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sending…'));
      await t.pump();
      expect(calls, 1, reason: 'not sent twice');
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      expect(find.byType(ReportSheet), findsNothing);
      pending.complete(ReportResult.sent);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    for (final result in ReportResult.values) {
      testWidgets('fits at text size 2 with the keyboard: $result', (t) async {
        t.view.physicalSize = const Size(1080, 2340);
        t.view.devicePixelRatio = 3;
        t.view.viewInsets = const FakeViewPadding(bottom: 900);
        addTearDown(t.view.reset);
        await t.pumpWidget(
          app(
            MediaQuery.withClampedTextScaling(
              minScaleFactor: 2,
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: ReportSheet(
                  answer: answer(),
                  textOf: (_) => 'One wave only.',
                  send: (_) async => result,
                ),
              ),
            ),
          ),
        );
        await t.ensureVisible(find.text('Something else'));
        await t.tap(find.text('Something else'));
        await t.pump();
        await t.ensureVisible(find.text('Send'));
        await t.pumpAndSettle();
        await t.tap(find.text('Send'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          find.text('Send'),
          result == ReportResult.sent ? findsNothing : findsOneWidget,
        );
      });
    }

    testWidgets('the app\'s own notes cannot be reported', (t) async {
      Future<void> card(GroundedAnswer a) => t.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                AnswerCard(
                  key: UniqueKey(),
                  answer: a,
                  grounded: a.fromGuides,
                  done: true,
                ),
              ],
            ),
          ),
        ),
      );
      await card(answer()..fromGuides = false);
      expect(find.text('Report this answer'), findsNothing);
      await card(answer()..text = '$answerErrorMark/Users/someone/x]');
      expect(find.text('Report this answer'), findsNothing);

      // Broke off: the AI's part can be reported, without the error.
      await card(answer()..text = 'One wave$answerErrorMark/Users/someone/x]');
      await t.tap(find.text('Report this answer'));
      await t.pumpAndSettle();
      final sheet = t.widget<ReportSheet>(find.byType(ReportSheet));
      expect(sheet.textOf(true), 'One wave');
    });

    testWidgets('opens from a finished answer only', (t) async {
      Widget card(bool done) => app(
        Scaffold(
          body: ListView(
            children: [
              AnswerCard(answer: answer(), grounded: true, done: done),
            ],
          ),
        ),
      );
      await t.pumpWidget(card(false));
      expect(find.text('Report this answer'), findsNothing);
      await t.pumpWidget(card(true));
      await t.tap(find.text('Report this answer'));
      await t.pumpAndSettle();
      expect(find.text('Report an answer'), findsOneWidget);
    });
  });
}

class _RealHttp extends HttpOverrides {}
