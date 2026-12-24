import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kDebugMode;
import 'package:package_info_plus/package_info_plus.dart';

import '../knowledge/grounded_answer.dart';

/// What is wrong with an answer, as the relay knows it (services/report).
enum ReportReason { harmful, wrong, other }

/// A report about one AI answer (Google Play asks for one inside the app).
/// It holds only what the report sheet shows: no name, address, position
/// or ID. Sent only when the user presses "Send".
class AnswerReport {
  const AnswerReport({
    required this.reason,
    required this.answer,
    required this.lang,
    required this.fromBase,
    this.question,
    this.comment = '',
    this.sources = const [],
  });

  final ReportReason reason;

  /// The answer as shown.
  final String answer;
  final String lang;

  /// Answered by a base; its name is not sent.
  final bool fromBase;

  /// Only when the user chose to include it.
  final String? question;
  final String comment;

  /// Titles of the guides' pages the answer was made from.
  final List<String> sources;

  /// Longest comment, in characters. The relay's limits
  /// (services/report/src/index.js) must not be lower than these.
  static const maxComment = 1000;

  Map<String, String> toJson({required String app}) => {
    'reason': reason.name,
    'answer': _cut(answer, 8000),
    if (question != null) 'question': _cut(question!, 2000),
    if (comment.trim().isNotEmpty) 'comment': _cut(comment.trim(), maxComment),
    if (sources.isNotEmpty) 'sources': _cut(sources.join('\n'), 2000),
    // A base names the language itself: only a plain code goes out.
    'lang': RegExp(r'^[A-Za-z-]{2,10}$').hasMatch(lang) ? lang : 'other',
    'app': app,
    'platform': defaultTargetPlatform.name,
    'answeredBy': fromBase ? 'base' : 'device',
  };

  /// By code points, so no character is cut in half.
  static String _cut(String s, int max) =>
      s.runes.length <= max ? s : String.fromCharCodes(s.runes.take(max));
}

/// The pages [a] was made from, each once.
List<String> reportSources(GroundedAnswer a) => {
  for (final p in [
    if (a.waterPassage case final p?) p else for (final h in a.hits) h.passage,
  ])
    '${p.source.publisher}「${p.source.title}」',
}.toList();

enum ReportResult {
  sent,

  /// No connection was made.
  offline,

  /// Something answered, but did not take the report.
  refused,

  /// The connection broke: the report may have arrived.
  failed,
}

/// Where reports go: the relay in services/report.
const reportUrl = 'https://report.lychnion.com/v1/answer';

/// Sends [report] once. Nothing is kept or tried again later: when it
/// fails, the sheet stays open and the user decides. [to] is for tests.
Future<ReportResult> sendAnswerReport(
  AnswerReport report, {
  Uri? to,
  Duration limit = const Duration(seconds: 20),
}) async {
  final url = to ?? Uri.parse(reportUrl);
  // Never in clear text over the internet.
  if (!url.isScheme('https') && !(kDebugMode && url.host == '127.0.0.1')) {
    return ReportResult.refused;
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final info = await PackageInfo.fromPlatform();
    final body = utf8.encode(
      jsonEncode(report.toJson(app: '${info.version}+${info.buildNumber}')),
    );
    return await _post(client, url, body).timeout(limit);
  } on SocketException {
    return ReportResult.offline;
  } on HandshakeException {
    // Such as a Wi-Fi sign-in page in between: nothing was sent yet.
    return ReportResult.offline;
  } on Object {
    return ReportResult.failed;
  } finally {
    client.close(force: true);
  }
}

Future<ReportResult> _post(HttpClient client, Uri url, List<int> body) async {
  final req = await client.postUrl(url);
  req
    ..followRedirects = false
    ..headers.contentType = ContentType('application', 'json')
    ..contentLength = body.length
    ..add(body);
  final res = await req.close();
  // Only the relay's own answer counts: the sign-in page of a public
  // Wi-Fi answers 200 or a redirect.
  return res.statusCode == HttpStatus.noContent
      ? ReportResult.sent
      : ReportResult.refused;
}
