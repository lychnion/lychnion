import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../download/publisher_list.dart' show cleanShownText;
import '../facts/fact.dart';
import '../knowledge/grounded_answer.dart';
import 'answer_signing.dart';
import 'base_protocol.dart';

/// The base has too many questions, or this one waited too long there
/// (503, 429).
class BaseBusy extends HttpException {
  const BaseBusy(super.message, {this.oneQuestion = false});

  /// 429: another question from this phone's address is not finished yet
  /// (phones behind one hotspot share an address).
  final bool oneQuestion;
}

/// The person stopped waiting for the base's answer.
class BaseLeft implements Exception {
  const BaseLeft();
}

/// The base does not know this address (404), for example an older one
/// asked for a place in line.
class BaseNotFound extends HttpException {
  const BaseNotFound(super.message);
}

/// Asks a base computer on the local network (see BaseServer).
///
/// Anything on the Wi-Fi can claim to be a base, so nothing it sends is
/// trusted: every answer is size and time limited, and what does not look
/// like the protocol throws ([FormatException], [HttpException],
/// [TimeoutException]), so the phone answers itself instead.
class BaseClient {
  BaseClient(
    this.url, {
    this.patience = const Duration(minutes: 2),
    this.longestWait = const Duration(minutes: 12),
    this.placeEvery = const Duration(seconds: 2),
  });

  /// For example http://192.168.1.20:8642
  final String url;

  /// The base's name, cleaned for showing (at most 60 characters).
  String? name;

  /// /info is a few hundred bytes.
  static const maxInfoBytes = 16 * 1024;

  /// An answer, or a base's facts: a few kilobytes, rarely more.
  static const maxBodyBytes = 1 << 20;

  /// Facts taken from one pull; a base never has this many.
  static const maxFacts = 500;

  /// Without a sign of the base for this long an answer is given up. An
  /// older base cannot tell the place in line: then this is the whole wait.
  final Duration patience;

  /// The longest wait for an answer, however long the base says the line
  /// is: anything on the Wi-Fi can say so. More than a base lets a
  /// question wait (BaseServer.longestWait), with time to answer it.
  final Duration longestWait;

  /// How often the place in line is asked for.
  final Duration placeEvery;

  final _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..idleTimeout = const Duration(seconds: 5);

  /// Checks that the base is reachable and remembers its name.
  Future<Map<String, dynamic>> info() async {
    final j = await _json(
      'GET',
      '/info',
      timeout: const Duration(seconds: 5),
      maxBytes: maxInfoBytes,
    );
    final n = j['name'];
    name = cleanShownText(n is String ? n : null);
    return j;
  }

  /// The base's current facts (shelter status, blocked roads, warnings).
  /// Facts that are not well formed are left out.
  Future<List<Fact>> facts() async {
    final j = await _json(
      'GET',
      '/facts',
      timeout: const Duration(seconds: 10),
    );
    final raw = j['facts'];
    if (raw is! List) throw const FormatException('base: no facts');
    final out = <Fact>[];
    for (final f in raw.take(maxFacts)) {
      try {
        out.add(Fact.fromJson((f as Map).cast<String, dynamic>()));
      } on Object {
        // Not a fact (TypeError, FormatException, ArgumentError).
      }
    }
    return out;
  }

  /// The base's answer. Throws on network errors or timeouts, so the
  /// caller can fall back to the phone's own model.
  ///
  /// With [pinnedKey] (the key from the base's QR code) the answer must be
  /// signed by that key for this question, or [BadAnswerSignature] is
  /// thrown. An answer without a signature (an older base) comes back
  /// with [GroundedAnswer.baseUnsigned], unless [requireSignature] (this
  /// base has signed before: someone took the signature off on the way).
  ///
  /// [onPlace] is called with the number of questions before this one,
  /// again and again while it waits (0: it is being answered). Never with
  /// an older base, which does not know. The number is not signed: it is
  /// only shown.
  ///
  /// When [leave] completes, the question leaves the base's line and this
  /// throws [BaseLeft].
  Future<GroundedAnswer> ask(
    String question, {
    String? pinnedKey,
    bool requireSignature = false,
    void Function(int ahead)? onPlace,
    Future<void>? leave,
  }) async {
    final nonce = newAnswerNonce();
    // Not the nonce: that one belongs to the signature.
    final ticket = newAnswerNonce();
    final wait = _Wait(patience, longestWait);
    unawaited(leave?.then((_) => wait.stop(const BaseLeft())));
    unawaited(_watchPlace(ticket, wait, onPlace));
    final Map<String, dynamic> j;
    final List<int> sent;
    final Uint8List body;
    final String? signature;
    try {
      (j, sent, body, signature) = await _request(
        'POST',
        '/ask',
        body: {'question': question, 'nonce': nonce, 'ticket': ticket},
        wait: wait,
        maxBytes: maxBodyBytes,
      );
    } finally {
      wait.end();
    }
    final answer = answerFromWire(j, asked: question);
    if (pinnedKey == null) return answer;
    switch (await checkAnswerSignature(
      header: signature,
      nonce: nonce,
      request: sent,
      body: body,
      pinnedKey: pinnedKey,
    )) {
      case AnswerSignature.bad:
        throw const BadAnswerSignature('bad signature');
      case AnswerSignature.missing when requireSignature:
        throw const BadAnswerSignature('signature missing');
      case AnswerSignature.missing:
        return answer..baseUnsigned = true;
      case AnswerSignature.valid:
        return answer;
    }
  }

  /// Asks for the place in line until [wait] ends or the base does not
  /// know (an older one: 404). While others are ahead, each answer from
  /// the base starts the patience of [wait] again.
  Future<void> _watchPlace(
    String ticket,
    _Wait wait,
    void Function(int ahead)? onPlace,
  ) async {
    var turn = false;
    while (true) {
      await wait.pause(placeEvery);
      if (wait.isEnded) return;
      try {
        final (j, _, _, _) = await _request(
          'GET',
          '/place?ticket=$ticket',
          wait: _Wait(const Duration(seconds: 5), const Duration(seconds: 5)),
          maxBytes: maxInfoBytes,
        );
        final ahead = j['ahead'];
        if (wait.isEnded) return;
        // Not in the line (any more): its answer or an error is coming.
        if (ahead is! int || ahead < 0 || ahead > maxAhead) continue;
        // Its turn has come: the answer has the usual time from then on,
        // however long the base says it is at it.
        if (ahead > 0 || !turn) wait.goOn();
        turn = ahead == 0;
        onPlace?.call(ahead);
      } on BaseNotFound {
        return;
      } on Object {
        // Asked again; without an answer the patience runs out.
      }
    }
  }

  /// A place further back than this is not one.
  static const maxAhead = 999;

  /// One request; [timeout] covers all of it, [maxBytes] the body.
  Future<Map<String, dynamic>> _json(
    String method,
    String path, {
    Map<String, Object?>? body,
    required Duration timeout,
    int maxBytes = maxBodyBytes,
  }) async => (await _request(
    method,
    path,
    body: body,
    wait: _Wait(timeout, timeout),
    maxBytes: maxBytes,
  )).$1;

  /// One request: the decoded answer, the request body as sent, the
  /// answer's bytes as received, and the base's answer signature if it
  /// sent one.
  Future<(Map<String, dynamic>, List<int>, Uint8List, String?)> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
    required _Wait wait,
    required int maxBytes,
  }) async {
    final sent = body == null ? const <int>[] : utf8.encode(jsonEncode(body));
    final (int, Uint8List, String?) got;
    final pending = _Pending();
    try {
      got = await Future.any([
        _fetch(method, path, body == null ? null : sent, maxBytes, pending),
        wait.over.then((why) => throw why),
      ]);
    } on Object catch (e) {
      if (e is! TimeoutException && e is! BaseLeft) rethrow;
      // The request may still be open (a base that sends slowly or not
      // at all): end this one only. Others (an answer while facts are
      // pulled) go on.
      pending.cancel();
      rethrow;
    } finally {
      wait.end();
    }
    final (status, bytes, signature) = got;
    final Object? j;
    try {
      j = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw HttpException('base: $status, not an answer');
    }
    if (j is! Map<String, dynamic>) {
      throw HttpException('base: $status, not an answer');
    }
    if (status != 200) {
      // The base's own words, cleaned: they are shown and logged.
      final e = j['error'];
      final message =
          'base: $status ${cleanShownText(e is String ? e : null) ?? ''}'
              .trim();
      throw switch (status) {
        HttpStatus.notFound => BaseNotFound(message),
        HttpStatus.tooManyRequests => BaseBusy(message, oneQuestion: true),
        HttpStatus.serviceUnavailable => BaseBusy(message),
        _ => HttpException(message),
      };
    }
    return (j, sent, bytes, signature);
  }

  Future<(int, Uint8List, String?)> _fetch(
    String method,
    String path,
    List<int>? body,
    int maxBytes,
    _Pending pending,
  ) async {
    final req = await _http.openUrl(method, Uri.parse('$url$path'));
    pending.request = req;
    // Timed out while connecting: not sent at all.
    if (pending.cancelled) req.abort();
    req.followRedirects = false;
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(body);
    }
    final res = await req.close();
    if (res.contentLength > maxBytes) {
      // Not read, not kept open: the connection is closed at once.
      (await res.detachSocket()).destroy();
      throw HttpException('base: answer too large');
    }
    final out = BytesBuilder(copy: false);
    final done = Completer<void>();
    late final StreamSubscription<List<int>> sub;
    sub = res.listen(
      (chunk) {
        if (out.length + chunk.length > maxBytes) {
          unawaited(sub.cancel());
          done.completeError(HttpException('base: answer too large'));
          return;
        }
        out.add(chunk);
      },
      onError: (Object e, StackTrace st) {
        if (!done.isCompleted) done.completeError(e, st);
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    // A timeout cancels this: the connection closes, not kept waiting.
    pending.response = sub;
    if (pending.cancelled) unawaited(sub.cancel());
    await done.future;
    return (
      res.statusCode,
      out.takeBytes(),
      // Sent more than once: never one valid signature, and never a
      // throw (HttpHeaders.value would throw on a list).
      res.headers[answerSignatureHeader]?.join(','),
    );
  }

  void close() => _http.close(force: true);
}

/// How long a request may take: until the patience passed without [goOn],
/// or the longest time in all.
class _Wait {
  _Wait(this.patience, Duration longest) {
    _silent = Timer(patience, _giveUp);
    _longest = Timer(longest, _giveUp);
  }

  final Duration patience;
  late Timer _silent;
  late final Timer _longest;
  final _over = Completer<Exception>();
  final _ended = Completer<void>();

  /// Completes with the reason when it took too long or [stop] was called;
  /// never after [end].
  Future<Exception> get over => _over.future;
  bool get isEnded => _ended.isCompleted;

  void _giveUp() => stop(TimeoutException('base: no answer'));

  void stop(Exception why) {
    if (!isEnded && !_over.isCompleted) _over.complete(why);
  }

  /// Waits for [time], or until [end].
  Future<void> pause(Duration time) async {
    final done = Completer<void>();
    final timer = Timer(time, done.complete);
    await Future.any([done.future, _ended.future]);
    timer.cancel();
  }

  /// The base is there: be patient again.
  void goOn() {
    if (isEnded) return;
    _silent.cancel();
    _silent = Timer(patience, _giveUp);
  }

  void end() {
    if (isEnded) return;
    _silent.cancel();
    _longest.cancel();
    _ended.complete();
  }
}

/// One request in flight, so a timeout can end just that one.
class _Pending {
  HttpClientRequest? request;
  StreamSubscription<List<int>>? response;
  var cancelled = false;

  void cancel() {
    cancelled = true;
    request?.abort();
    unawaited(response?.cancel());
  }
}
