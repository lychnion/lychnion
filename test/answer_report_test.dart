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
        expect(result, ReportResult.failed, reason: '$status');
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
        ReportResult.failed,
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
              shownText: 'One wave only.',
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
      expect(find.textContaining('No internet connection'), findsOneWidget);
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(sent, hasLength(2));
      expect(sent.last.comment, 'Not true');
      expect(find.textContaining('Thank you'), findsOneWidget);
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
