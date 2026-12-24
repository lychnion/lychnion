// Many phones asking one base at once (lychnion/lychnion#5): the order,
// the place in line, leaving, limits, and old and new apps and bases.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/base/answer_signing.dart';
import 'package:lychnion/base/base_checks.dart';
import 'package:lychnion/base/base_client.dart';
import 'package:lychnion/base/base_server.dart';
import 'package:lychnion/knowledge/grounded_answer.dart';
import 'package:lychnion/knowledge/knowledge_package.dart';
import 'package:lychnion/llm/local_llm.dart';

import 'support/fake_llm.dart';

/// Answers one question each time [next] is called.
class _StepLlm extends FakeLlm {
  final _gates = <Completer<void>>[];
  var stops = 0;

  int get started => _gates.length;
  void next() => _gates.last.complete();

  @override
  Stream<String> ask(String prompt, {void Function(AnswerStats)? onDone}) {
    prompts.add(prompt);
    final gate = Completer<void>();
    _gates.add(gate);
    return Stream.fromFuture(gate.future.then((_) => '高い所へ [1]。'));
  }

  @override
  Future<void> stop() async {
    stops++;
    if (_gates.isNotEmpty && !_gates.last.isCompleted) _gates.last.complete();
  }
}

/// Waits for a state, not for a time a slow machine may need.
Future<void> _until(FutureOr<bool> Function() ready) async {
  for (var i = 0; i < 500; i++) {
    if (await ready()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  throw TimeoutException('state not reached');
}

void main() {
  final pkg = KnowledgePackage.open('assets/packages/jp.bousai.core.sqlite');
  const question = '津波は一回だけですか？';
  late _StepLlm llm;
  late BaseServer server;
  late String url;
  final clients = <HttpClient>[];

  Future<void> start({
    int perPhone = 100,
    int maxQuestions = 24,
    int maxQuestionsNoPlace = 8,
    Duration maxWait = const Duration(seconds: 100),
    Duration longestWait = const Duration(minutes: 10),
  }) async {
    llm = _StepLlm();
    server = BaseServer(
      answerer: GroundedAnswerer(llm, pkg),
      name: 'Test base',
      maxQuestionsPerPhone: perPhone,
      maxQuestions: maxQuestions,
      maxQuestionsNoPlace: maxQuestionsNoPlace,
      maxWait: maxWait,
      longestWait: longestWait,
    );
    await server.start(port: 0, address: InternetAddress.loopbackIPv4);
    url = 'http://127.0.0.1:${server.port}';
  }

  tearDown(() async {
    for (final c in clients) {
      c.close(force: true);
    }
    clients.clear();
    await server.stop();
  });

  /// One phone's question, on a connection of its own, and how to leave.
  ({Future<int> status, void Function() leave}) ask([String? ticket]) {
    final c = HttpClient();
    clients.add(c);
    Future<int> send() async {
      final req = await c.postUrl(Uri.parse('$url/ask'));
      req.add(
        utf8.encode(jsonEncode({'question': question, 'ticket': ?ticket})),
      );
      final res = await req.close();
      await res.drain<void>();
      return res.statusCode;
    }

    return (
      status: send().catchError((Object _) => 0),
      leave: () => c.close(force: true),
    );
  }

  Future<Object?> place(String ticket) async {
    final c = HttpClient();
    try {
      final req = await c.getUrl(Uri.parse('$url/place?ticket=$ticket'));
      final j = jsonDecode(await utf8.decodeStream(await req.close())) as Map;
      expect(j.keys, unorderedEquals(['v', 'ahead']));
      return j['ahead'];
    } finally {
      c.close(force: true);
    }
  }

  /// Phones 0, 1, 2… in this order in the line.
  String t(int i) => 'ticket-$i'.padRight(20, 'x');
  Future<List<({Future<int> status, void Function() leave})>> line(
    int n,
  ) async {
    final all = <({Future<int> status, void Function() leave})>[];
    for (var i = 0; i < n; i++) {
      all.add(ask(t(i)));
      await _until(() async => await place(t(i)) == i);
    }
    return all;
  }

  group('the line', () {
    test('first come, first served; every place moves up', () async {
      await start();
      final phones = await line(4);
      for (var turn = 0; turn < 4; turn++) {
        expect(
          [for (var i = turn; i < 4; i++) await place(t(i))],
          [for (var i = 0; i < 4 - turn; i++) i],
        );
        await _until(() => llm.started == turn + 1);
        llm.next();
        expect(await phones[turn].status, 200);
        expect(await place(t(turn)), isNull);
      }
      expect(server.answered, 4);
    });

    test('a phone that leaves gives up its place at once', () async {
      await start();
      final phones = await line(4);
      phones[1].leave();
      await _until(() async => await place(t(3)) == 2);
      expect(await place(t(2)), 1);
      expect(await place(t(1)), isNull);
      expect(llm.stops, 0);
      // The one being answered leaves: the next one's turn comes.
      phones[0].leave();
      await _until(() async => await place(t(2)) == 0);
      await _until(() => llm.started == 2);
      llm.next();
      expect(await phones[2].status, 200);
      expect(await place(t(3)), 0);
      // The model never saw the question of the phone that left the line.
      await _until(() => llm.started == 3);
      expect(llm.prompts, hasLength(3));
    });

    test('a model that fails does not hold up the ones behind', () async {
      await start();
      final phones = await line(2);
      llm._gates.last.completeError(StateError('model'));
      expect(await phones[0].status, 500);
      await _until(() => llm.started == 2);
      llm.next();
      expect(await phones[1].status, 200);
    });

    test('nothing is said about others or to a wrong ticket', () async {
      await start();
      await line(1);
      expect(await place('someone-elses-ticket'), isNull);
      expect(await place(''), isNull);
    });
  });

  group('limits', () {
    test('one phone, one question, with or without a ticket', () async {
      await start(perPhone: 1);
      await line(1);
      expect(await ask(t(1)).status, 429);
      expect(await ask().status, 429);
      expect(server.questionsWaiting, 1);
    });

    test('a full line refuses at once', () async {
      await start(maxQuestions: 3);
      await line(3);
      expect(await ask(t(3)).status, 503);
      expect(await place(t(2)), 2);
    });

    test('a phone that cannot show its place is not put far back', () async {
      await start(maxQuestionsNoPlace: 2);
      final phones = await line(2);
      expect(await ask().status, 503);
      // One that can still gets a place.
      ask(t(2));
      await _until(() async => await place(t(2)) == 2);
      llm.next();
      expect(await phones[0].status, 200);
      await _until(() => llm.started == 2);
      llm.next();
      expect(await phones[1].status, 200);
      // Room again.
      final old = ask();
      await _until(() => server.questionsWaiting == 2);
      await _until(() => llm.started == 3);
      llm.next();
      await _until(() => llm.started == 4);
      llm.next();
      expect(await old.status, 200);
    });
  });

  group('nobody waits for nothing', () {
    test('silent too long: told at once, not at its turn', () async {
      await start(maxWait: const Duration(milliseconds: 300));
      ask(t(0));
      await _until(() => llm.started == 1);
      // The first is still being answered when the second is told.
      expect(await ask(t(1)).status, 503);
      expect(await ask().status, 503);
      expect(llm.started, 1);
      expect(server.questionsWaiting, 1);
    });

    test('asking for the place keeps it, up to the longest wait', () async {
      await start(
        maxWait: const Duration(milliseconds: 1500),
        longestWait: const Duration(milliseconds: 4000),
      );
      ask(t(0));
      await _until(() => llm.started == 1);
      final waited = Stopwatch()..start();
      int? ended;
      unawaited(ask(t(1)).status.then((s) => ended = s));
      await _until(() async => await place(t(1)) == 1);
      while (ended == null && waited.elapsed < const Duration(seconds: 10)) {
        await place(t(1));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(ended, 503);
      expect(waited.elapsedMilliseconds, greaterThan(3000));
    });
  });

  group('the app', () {
    BaseClient client({
      Duration patience = const Duration(minutes: 2),
      Duration longestWait = const Duration(minutes: 12),
    }) {
      final c = BaseClient(
        url,
        patience: patience,
        longestWait: longestWait,
        placeEvery: const Duration(milliseconds: 20),
      );
      addTearDown(c.close);
      return c;
    }

    test('is told its place while it waits, then gets its answer', () async {
      await start();
      final others = await line(2);
      final places = <int>[];
      final answer = client().ask(question, onPlace: places.add);
      await _until(() => places.contains(2));
      llm.next();
      await others[0].status;
      await _until(() => places.contains(1));
      await _until(() => llm.started == 2);
      llm.next();
      await _until(() => places.contains(0));
      await _until(() => llm.started == 3);
      llm.next();
      expect((await answer).text, '高い所へ [1]。');
      // Only forwards, and nothing after the answer.
      expect(places.toSet().toList(), [2, 1, 0]);
      final n = places.length;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(places, hasLength(n));
    });

    test('waits past its patience while the base says its place', () async {
      await start();
      await line(1);
      final answer = client(patience: const Duration(seconds: 2)).ask(question);
      await _until(() => server.questionsWaiting == 2);
      await Future<void>.delayed(const Duration(milliseconds: 3500));
      llm.next();
      await _until(() => llm.started == 2);
      llm.next();
      expect((await answer).text, '高い所へ [1]。');
    });

    test('gives up after the longest wait, and leaves the line', () async {
      await start();
      await line(1);
      await expectLater(
        client(longestWait: const Duration(milliseconds: 300)).ask(question),
        throwsA(isA<TimeoutException>()),
      );
      await _until(() => server.questionsWaiting == 1);
    });

    test('disconnecting leaves the line', () async {
      await start();
      await line(1);
      final c = client();
      final answer = c.ask(question).then((_) => 'answer', onError: (_) => '');
      await _until(() => server.questionsWaiting == 2);
      c.close();
      expect(await answer, '');
      await _until(() => server.questionsWaiting == 1);
    });

    test('knows a busy base from one that is gone', () async {
      await start(maxQuestions: 1);
      await line(1);
      Future<BaseReply> reply() => askBase(
        client(),
        question,
        pinnedKey: null,
        settings: null,
        userRegion: () async => 'JP',
      );
      final busy = await reply();
      expect((busy.answer, busy.busy, busy.refused), (null, true, false));
      await server.stop();
      final gone = await reply();
      expect((gone.answer, gone.busy, gone.refused), (null, false, false));
    });
  });

  group('old and new together', () {
    test('an older app (no ticket) with this base', () async {
      await start();
      await line(1);
      final old = ask();
      await _until(() => server.questionsWaiting == 2);
      llm.next();
      await _until(() => llm.started == 2);
      llm.next();
      expect(await old.status, 200);
    });

    /// A base that answers after [after] and says [place] for a place
    /// (null: 404, as a base from before this).
    Future<List<String>> fakeBase({
      required Duration after,
      Object? Function()? place,
    }) async {
      await start();
      final fake = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => fake.close(force: true));
      url = 'http://127.0.0.1:${fake.port}';
      final asked = <String>[];
      fake.listen((req) async {
        asked.add(req.uri.path);
        await req.drain<void>();
        final res = req.response..headers.contentType = ContentType.json;
        if (req.uri.path == '/ask') {
          await Future<void>.delayed(after);
          res.write(
            jsonEncode({
              'v': 1,
              'question': question,
              'text': 'ok',
              'alerts': <Object>[],
              'hits': <Object>[],
            }),
          );
        } else if (place == null) {
          res
            ..statusCode = 404
            ..write('{"error":"not found"}');
        } else {
          res.write(jsonEncode({'v': 1, 'ahead': place()}));
        }
        await res.close();
      });
      return asked;
    }

    BaseClient client(Duration patience) {
      final c = BaseClient(
        url,
        patience: patience,
        placeEvery: const Duration(milliseconds: 20),
      );
      addTearDown(c.close);
      return c;
    }

    test('this app with an older base: no place, the same answer', () async {
      final asked = await fakeBase(after: const Duration(milliseconds: 300));
      final a = await client(const Duration(seconds: 5))
          .ask(question, onPlace: (_) => fail('an older base knows no place'));
      expect(a.text, 'ok');
      // Asked once, then never again.
      expect(asked, unorderedEquals(['/ask', '/place']));
    });

    test('this app with an older base waits no longer than before', () async {
      await fakeBase(after: const Duration(seconds: 3));
      await expectLater(
        client(const Duration(milliseconds: 300)).ask(question),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('a place that is not one is not shown and wins no time', () async {
      final bad = <Object?>[-1, 1000, '3', 2.5, null, true];
      var i = 0;
      await fakeBase(
        after: const Duration(seconds: 20),
        place: () => bad[i++ % bad.length],
      );
      await expectLater(
        client(const Duration(seconds: 2))
            .ask(question, onPlace: (n) => fail('shown: $n')),
        throwsA(isA<TimeoutException>()),
      );
      expect(i, greaterThanOrEqualTo(bad.length));
    });
  });

  test('a ticket has the form the base accepts', () {
    expect(isAnswerNonce(newAnswerNonce()), isTrue);
    // The browser page's: 16 bytes in hex.
    expect(isAnswerNonce('0123456789abcdef' * 2), isTrue);
  });
}
