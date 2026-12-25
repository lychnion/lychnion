// Many phones asking one base at once (lychnion/lychnion#5): the real
// BaseServer and BaseClient, over loopback, with a model that only waits.
//
//   flutter test tool/eval/base_queue_load.dart
//
// With BASE=http://127.0.0.1:8642 it asks a running base instead (a real
// model). All clients here share one address and a base takes one question
// per address, so build that base with maxQuestionsPerPhone: 1000 for its
// BaseServer (lib/ask/base_sharing.dart), under a test app id. Never commit
// that.
//
// Prints one line per scenario; the numbers are in docs/shelter-results.md.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/base/answer_signing.dart';
import 'package:lychnion/base/base_client.dart';
import 'package:lychnion/base/base_server.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/llm/local_llm.dart';

import '../../test/support/fake_llm.dart';

/// Takes [perAnswer] for each answer.
class _SlowLlm extends FakeLlm {
  _SlowLlm(this.perAnswer) : super(['高い所へ [1]。']);
  final Duration perAnswer;

  @override
  Stream<String> ask(String prompt, {void Function(AnswerStats)? onDone}) =>
      Stream.fromFuture(Future.delayed(perAnswer, () => '高い所へ [1]。'));
}

/// Found in the guides, so every one of them needs the model.
const _question = '津波は一回だけですか？';

/// How one client's wait ended, and after how long.
/// [place]: whether it was told its place in line.
typedef _End = (String how, double seconds, bool place);

String _short(Object e) => e is TimeoutException
    ? 'timeout'
    : RegExp(r'\b[45]\d\d\b').firstMatch('$e')?[0] ?? e.runtimeType.toString();

Future<_End> _app(String url) async {
  final c = BaseClient(url);
  final t = Stopwatch()..start();
  String how;
  var place = false;
  try {
    await c.ask(_question, onPlace: (n) => place = place || n > 0);
    how = 'answered';
  } on Object catch (e) {
    how = _short(e);
  } finally {
    c.close();
  }
  return (how, t.elapsedMilliseconds / 1000, place);
}

/// What the browser page does: its question with a ticket, and its place
/// asked for every 2 s. A browser's own time limit is not here.
Future<_End> _page(String url) async {
  final c = HttpClient();
  final t = Stopwatch()..start();
  String how;
  var place = false;
  final ticket = newAnswerNonce();
  final poll = Timer.periodic(const Duration(seconds: 2), (_) async {
    try {
      final req = await c.getUrl(Uri.parse('$url/place?ticket=$ticket'));
      final body = await utf8.decodeStream(await req.close());
      final ahead = (jsonDecode(body) as Map)['ahead'];
      place = place || ahead is int && ahead > 0;
    } on Object {
      // Closed at the end.
    }
  });
  try {
    final req = await c.postUrl(Uri.parse('$url/ask'));
    req.headers.contentType = ContentType.json;
    req.add(
      utf8.encode(
        jsonEncode({'question': _question, 'lang': 'ja', 'ticket': ticket}),
      ),
    );
    final res = await req.close();
    await res.drain<void>();
    how = res.statusCode == 200 ? 'answered' : '${res.statusCode}';
  } on Object catch (e) {
    how = _short(e);
  } finally {
    poll.cancel();
    c.close(force: true);
  }
  return (how, t.elapsedMilliseconds / 1000, place);
}

/// Half apps, half browser pages, all at the same moment.
Future<void> _run(String label, String url, int phones) async {
  final ends = await Future.wait([
    for (var i = 0; i < phones; i++) i.isEven ? _app(url) : _page(url),
  ]);
  final by = <String, List<double>>{};
  for (final (how, s, _) in ends) {
    (by[how] ??= []).add(s);
  }
  final out = [
    for (final MapEntry(:key, :value) in by.entries)
      '$key ${value.length} (${(value..sort()).first.toStringAsFixed(1)}'
          ' / ${value[value.length ~/ 2].toStringAsFixed(1)}'
          ' / ${value.last.toStringAsFixed(1)} s)',
  ];
  // ignore: avoid_print
  print(
    '$label, $phones phones (min / median / max): ${out.join(', ')}; '
    'saw their place: ${ends.where((e) => e.$3).length}',
  );
}

void main() {
  test(
    'phones at once',
    timeout: const Timeout(Duration(minutes: 20)),
    () async {
      HttpOverrides.global = null;
      if (Platform.environment['BASE'] case final url?) {
        for (final phones in [5, 10, 20]) {
          await _run('real', url, phones);
        }
        return;
      }
      final pkg = KnowledgePackage.open(
        'assets/packages/jp.bousai.core.sqlite',
      );
      // Fake answers only wait, so the scenarios do not slow each other.
      await Future.wait([
        for (final s in [3, 10, 20])
          for (final phones in [5, 10, 20])
            () async {
              final base = BaseServer(
                answerer: GroundedAnswerer(_SlowLlm(Duration(seconds: s)), pkg),
                name: 'Load',
                maxQuestionsPerPhone: 1000,
                // One address for all clients, two connections each.
                maxConnectionsPerPhone: 1000,
              );
              await base.start(port: 0, address: InternetAddress.loopbackIPv4);
              await _run(
                '$s s per answer',
                'http://127.0.0.1:${base.port}',
                phones,
              );
              await base.stop();
            }(),
      ]);
    },
  );
}
