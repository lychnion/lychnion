import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;

import '../app/lang.dart' show appTextLang;
import '../facts/compact_codec.dart';
import '../facts/fact_store.dart';
import '../facts/signing.dart';
import 'answer_signing.dart';
import '../knowledge/grounded_answer.dart';
import 'base_discovery.dart' show isPrivateIPv4;
import 'base_library.dart';
import 'base_protocol.dart';
import 'base_web.dart';
import 'lan_sockets.dart';
import 'watched_socket.dart';

/// Answers questions from phones on the base's local network.
///
/// GET /       → a page for phones without the app (assets/web/base.html)
/// GET /web.json?lang=ja → that page's texts (no facts: it is not signed,
///                         lychnion/lychnion#116)
/// GET /info  → {name, model, package, version, key, signs_answers}
/// GET /facts → current facts (JSON, or ?compact=1 for radio-sized messages)
/// POST /ask  {"question": "…", "nonce": "…"} → an answer
///            (base_protocol.dart), signed when the app sent a nonce
///            (answer_signing.dart). With a "ticket" the phone can ask for its
///            place while it waits:
/// GET /place?ticket=… → {ahead}: how many questions are before it
/// GET /catalog.json        → signed records of what this base has
/// GET `/blobs/sha256/<hash>` → one of those files (resumable with Range)
///
/// No login: anyone on the base Wi-Fi may ask. One model, so questions
/// are answered one after another.
///
/// Anyone on the Wi-Fi can also send anything, so every request has
/// limits: at most [maxConnections] connections, [maxConnectionsPerPhone]
/// of them from one address, idle ones close after
/// [idleTimeout], a question is at most [maxBodyBytes] and must arrive
/// within [bodyTimeout], at most [maxQuestions] wait for the model
/// ([maxQuestionsNoPlace] for a phone that cannot show its place) and
/// [maxQuestionsPerPhone] per address, and a question that waited longer
/// than the phone waits ([maxWait]) is told so and dropped. A question
/// whose phone closed the connection is dropped too, and its answer
/// stopped when the model is on it already. Errors say what was wrong
/// in a few words, never the exception (paths, internals).
///
/// Without an [answerer] it only passes on files: a phone sharing its
/// downloads with phones nearby (`sharePort`, no /ask, no page).
class BaseServer {
  BaseServer({
    required this.answerer,
    required this.name,
    this.modelName = '',
    this.facts,
    this.codec,
    this.library,
    this.page,
    this.maxConnections = 100,
    this.maxConnectionsPerPhone = 24,
    this.idleTimeout = const Duration(seconds: 30),
    this.maxBodyBytes = 8 * 1024,
    this.bodyTimeout = const Duration(seconds: 10),
    this.maxQuestions = 24,
    this.maxQuestionsNoPlace = 8,
    this.maxQuestionsPerPhone = 1,
    this.maxWait = const Duration(seconds: 100),
    this.longestWait = const Duration(minutes: 10),
    this.pageKeepAlive = const Duration(seconds: 30),
    this.sendStall = const Duration(seconds: 30),
  });

  /// The page for phones without the app (HTML), or null for none.
  final String? page;

  /// Packages, maps and models passed on to phones (null: none).
  final BaseLibrary? library;

  /// Current facts the base shares with phones (GET /facts).
  final FactStore? facts;
  final CompactCodec? codec;

  final GroundedAnswerer? answerer;
  final String name;
  final String modelName;

  /// Open connections at most; more are closed at once. A Mac app may
  /// have only 256 files and sockets open, and the model needs some.
  final int maxConnections;

  /// Open connections from one address at most, so one device cannot take
  /// them all (lychnion/lychnion#36). Phones behind one hotspot share an
  /// address, so this is well above what one phone needs (a few at a
  /// time), and those phones also share [maxQuestionsPerPhone].
  final int maxConnectionsPerPhone;

  /// A connection without a request (or with half a request) closes
  /// after this, at most twice this.
  final Duration idleTimeout;

  /// A question's request body, in bytes.
  final int maxBodyBytes;

  /// The whole body of a question must arrive within this.
  final Duration bodyTimeout;

  /// Questions waiting for the model or being answered; more get 503.
  /// Each phone holds two or three connections while it waits, so this
  /// stays well under [maxConnections].
  final int maxQuestions;

  /// The same for a question without a ticket (an older app): its phone
  /// sees no place in line and gives up after 2 minutes, so a place far
  /// back would only make it wait for nothing.
  final int maxQuestionsNoPlace;

  /// Questions from one address at a time; more get 429.
  final int maxQuestionsPerPhone;

  /// The phone gives up 2 minutes after the last sign of the base
  /// (BaseClient.ask): a question that waited this long for the model
  /// gets 503 and loses its place (its phone may ask again). It is less
  /// than 2 minutes, so an answer started just before has time. Asking
  /// for its place (GET /place) starts this again.
  final Duration maxWait;

  /// A question waits at most this long, even when its phone keeps asking
  /// for its place.
  final Duration longestWait;

  /// While a question of the browser page waits, a space is sent this
  /// often: browsers end a request that stays silent (Firefox after 5
  /// minutes). JSON allows spaces before it.
  final Duration pageKeepAlive;

  /// A download that cannot send anything for this long (the phone
  /// stopped reading) is closed; a slow one goes on as long as data
  /// moves. Other responses (small) must be sent within this in all.
  /// [idleTimeout] does not cover a response being sent.
  final Duration sendStall;

  static const defaultPort = 8642;

  /// A phone sharing its downloads: another port, so it never clashes with
  /// a base computer on the same machine.
  static const sharePort = 8643;

  /// Called after a file was sent (its name), e.g. to count on screen.
  void Function(String file)? onBlobServed;
  static const _maxQuestionChars = 500;

  HttpServer? _server;
  ServerSocket? _socket;
  int answered = 0;

  /// Questions taken in, until they are answered or dropped.
  final _questions = <_Question>[];

  /// Questions waiting for the model, in the order they are answered, and
  /// the one it is on. One model: one question after another.
  final _line = <_Question>[];
  _Question? _running;

  /// Gives the model to the first in line, when it is free.
  void _next() {
    if (_running != null || _line.isEmpty) return;
    _running = _line.removeAt(0)..begin();
  }

  /// Takes [q] out of the line: the ones behind it move up at once.
  void _leaveLine(_Question q) {
    _line.remove(q);
    q.drop();
  }

  /// How many questions are answered before the one with [ticket] (0: it
  /// is being answered), or null when it is not in the line. Only for the
  /// address that asked it.
  @visibleForTesting
  int? ahead(String phone, String ticket) {
    bool same(_Question q) => q.phone == phone && q.ticket == ticket;
    if (_running case final q? when same(q)) return 0;
    final i = _line.indexWhere(same);
    if (i < 0) return null;
    _line[i].stillThere(maxWait);
    return i + (_running == null ? 0 : 1);
  }

  /// Questions that count for the limits: those whose phone is still
  /// there and waits. With [phone], only that address's.
  int _live([String? phone]) => _questions
      .where((q) => q.live && (phone == null || q.phone == phone))
      .length;

  /// Questions that count for the limits now.
  @visibleForTesting
  int get questionsWaiting => _live();

  /// Open connections by the phone's address and port, to tell when the
  /// phone of a question has gone.
  final _connections = <String, WatchedSocket>{};

  static String _connKey(InternetAddress a, int port) => '${a.address}:$port';

  /// Connections open now by address (every connection is watched until
  /// it ends). Counted apart from [_connections]: an IPv6 address has
  /// colons, so its keys cannot be matched by a prefix.
  final _openByAddress = <String, int>{};

  int _openFrom(InternetAddress a) => _openByAddress[a.address] ?? 0;

  Socket _watch(Socket s) {
    final w = WatchedSocket(s);
    final key = _connKey(s.remoteAddress, s.remotePort);
    final address = s.remoteAddress.address;
    _connections[key] = w;
    _openByAddress[address] = (_openByAddress[address] ?? 0) + 1;
    unawaited(
      w.gone.then((_) {
        if (identical(_connections[key], w)) _connections.remove(key);
        final left = (_openByAddress[address] ?? 1) - 1;
        if (left > 0) {
          _openByAddress[address] = left;
        } else {
          _openByAddress.remove(address);
        }
      }),
    );
    return w;
  }

  /// The port actually bound (useful with port 0 in tests).
  int get port => _server!.port;

  /// The local-network addresses listened on now (see [start]); empty
  /// with an explicit address.
  List<String> get addresses => switch (_socket) {
    final LanSockets s => _shown(s.addresses),
    _ => const [],
  };

  static const _loopback = '127.0.0.1';

  /// Where phones can connect: without loopback.
  static List<String> _shown(List<String> a) => [
    for (final x in a)
      if (x != _loopback) x,
  ];

  /// Called when [addresses] changed (a Wi-Fi joined or left, the hotspot
  /// turned on or off), so the screen shows where phones can connect.
  void Function(List<String> addresses)? onAddressesChanged;

  /// Starts listening on [port]. Without [address] only on this device's
  /// local-network addresses ([localAddresses]: Wi-Fi, hotspot or wired,
  /// private ranges, never mobile data), followed as the network changes
  /// (lychnion/lychnion#64), and on loopback. [address] binds that one
  /// address instead (tests).
  Future<void> start({int port = defaultPort, InternetAddress? address}) async {
    final ServerSocket socket;
    if (address != null) {
      socket = await ServerSocket.bind(address, port);
    } else {
      // Loopback too: only this computer reaches it, and the iOS
      // simulator and Android emulator reach a base on the same computer
      // that way. It is not shown ([addresses]).
      final lan = await LanSockets.bind(
        port,
        addresses: () async => [...await localAddresses(), _loopback],
      );
      // Loopback alone does not count: when no local-network address
      // could be bound (the port is taken there), starting fails, as it
      // did with one socket.
      if (_shown(lan.addresses).isEmpty && lan.lastError != null) {
        final error = lan.lastError!;
        await lan.close();
        throw error;
      }
      // Some addresses bound, another failed at start: say so.
      if (lan.lastError case final e?) _log('base_bind_failed', e);
      lan.onError = (e) => _log('base_bind_failed', e);
      lan.onChanged = (a) => onAddressesChanged?.call(_shown(a));
      socket = lan;
    }
    _socket = socket;
    late final HttpServer server;
    // HttpServer has no limit of its own: connections over the limit are
    // closed before it sees them.
    final limited = _LimitedSocket(
      socket,
      socket
          .where((s) {
            if (server.connectionsInfo().total < maxConnections &&
                _openFrom(s.remoteAddress) < maxConnectionsPerPhone) {
              return true;
            }
            s.destroy();
            return false;
          })
          .map<Socket>(_watch),
    );
    server = HttpServer.listenOn(limited)
      ..idleTimeout = idleTimeout
      ..serverHeader = null;
    _server = server;
    server.listen(
      (req) => unawaited(_handle(req)),
      onError: (Object e) => _log('base_error', e),
    );
  }

  /// Closes every connection and frees the port.
  Future<void> stop() async {
    await _server?.close(force: true);
    await _socket?.close();
  }

  /// IPv4 addresses phones can use, e.g. 192.168.1.20: Wi-Fi and hotspot
  /// first, never mobile data (other phones cannot reach it), and only
  /// private ranges: a public address would put the base on the
  /// internet. The base listens on exactly these (#64).
  static Future<List<String>> localAddresses() async {
    final all = [
      for (final i in await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      ))
        for (final a in i.addresses) (i.name, a),
    ];
    final unknown = unknownInterfaces(all);
    final key = unknown.join('|');
    if (unknown.isNotEmpty && key != _lastUnknown) {
      _log('base_interface_unknown', unknown.join(', '));
    }
    _lastUnknown = key;
    return pickLocalAddresses(all);
  }

  /// The unknown names logged last: logged again only when they change.
  static String? _lastUnknown;

  /// [localAddresses] from (interface name, address) pairs (tests).
  @visibleForTesting
  static List<String> pickLocalAddresses(
    List<(String, InternetAddress)> addresses,
  ) {
    // Only known Wi-Fi, hotspot, tethering and wired names (an unknown
    // name may be mobile data), and of those never a known mobile-data or
    // virtual one: a failure shows "no network", never mobile data (#64).
    final found = [
      for (final (name, a) in addresses)
        if (a.type == InternetAddressType.IPv4 &&
            !a.isLoopback &&
            !a.isLinkLocal &&
            _isLanIPv4(a) &&
            _lan.hasMatch(name) &&
            !_cellular.hasMatch(name) &&
            !_virtual.hasMatch(name))
          (name, a.address),
    ];
    int rank((String, String) x) => _wifi.hasMatch(x.$1) ? 0 : 1;
    found.sort((a, b) => rank(a).compareTo(rank(b)));
    return [for (final (_, a) in found) a];
  }

  /// 10/8, 172.16/12 and 192.168/16. Not 100.64/10, which carriers use
  /// for mobile data (discovery still accepts it, isPrivateIPv4).
  static bool _isLanIPv4(InternetAddress a) =>
      isPrivateIPv4(a) && !(a.rawAddress[0] == 100);

  /// Interfaces that may be the local network: Wi-Fi, hotspot, USB or
  /// Bluetooth tethering, Wi-Fi Direct and wired, on Android (wlan, swlan,
  /// ap, softap, rndis, usb, p2p, bt-pan, eth), Apple (en, bridge),
  /// Linux (wl…, en…, eth, br0) and Windows, whose names are in the
  /// system's language: "Wi-Fi", "WLAN", "Ethernet", "Local Area
  /// Connection* N" (its hotspot), "LAN…"; Japanese イーサネット and
  /// ローカル エリア接続; Chinese 以太网, 乙太網路, 本地连接, 區域連線;
  /// French "Connexion au réseau local"; Spanish "Conexión de área local".
  static final _lan = RegExp(
    r'^(wlan|swlan|ap|softap|wl|wi-?fi|en|eth|bridge|br\d|rndis|usb|p2p|'
    r'bt-pan|local area connection|lan|イーサネット|ローカル ?エリア接続|'
    r'以太网|乙太網路|本地连接|區域連線|connexion au réseau local|'
    r'conexión de área local)',
    caseSensitive: false,
  );

  /// Names of interfaces left out only because their name is not known
  /// (private address, not blocked): logged, so a missing name is found.
  @visibleForTesting
  static List<String> unknownInterfaces(
    List<(String, InternetAddress)> addresses,
  ) => {
    for (final (name, a) in addresses)
      if (a.type == InternetAddressType.IPv4 &&
          !a.isLoopback &&
          !a.isLinkLocal &&
          _isLanIPv4(a) &&
          !_lan.hasMatch(name) &&
          !_cellular.hasMatch(name) &&
          !_virtual.hasMatch(name))
        name,
  }.toList();

  /// Mobile data: Android (rmnet, r_rmnet, ccmni, ccemni, sipa, v4-rmnet),
  /// iOS (pdp_ip), Linux modems (wwan, wwp).
  static final _cellular = RegExp(
    r'^(rmnet|r_rmnet|v4-rmnet|ccmni|ccemni|sipa|pdp_ip|wwan|wwp)',
    caseSensitive: false,
  );

  /// VPNs, virtual machines and containers: private addresses, but not
  /// the Wi-Fi phones are on, and a VPN reaches other networks (#64).
  /// Windows uses friendly names ("vEthernet (WSL)", "VMware Network
  /// Adapter VMnet8").
  static final _virtual = RegExp(
    r'^(utun|tun|tap|wg|tailscale|zt|ipsec|ppp|docker|br-|veth|vboxnet|'
    r'vmnet|virbr|llw|awdl|vethernet|vmware|virtualbox|hyper-v|parallels|'
    r'vnic|lxc|cni|podman|flannel|openvpn|nordlynx|proton)',
    caseSensitive: false,
  );

  /// Wi-Fi and hotspot first (the QR code shows the first address): the
  /// phones are most likely there.
  static final _wifi = RegExp(
    r'^(wlan|swlan|ap|softap|wl|wi-?fi|en|bridge)',
    caseSensitive: false,
  );

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    res.headers.contentType = ContentType.json;
    try {
      if (req.method == 'GET' && req.uri.path == '/' && page != null) {
        res.headers.contentType = ContentType.html;
        res.headers.set('Cache-Control', 'no-cache');
        res.write(page);
        await _close(res);
      } else if (req.method == 'GET' && req.uri.path == '/web.json') {
        final lang = req.uri.queryParameters['lang'] ?? 'en';
        _send(
          res,
          200,
          webInfo(
            lang: appTextLang(lang),
            name: name,
            longestLine: maxQuestions,
          ),
        );
      } else if (req.method == 'GET' && req.uri.path == '/info') {
        final a = answerer;
        _send(res, 200, {
          'v': baseProtocolVersion,
          'name': name,
          'answers': a != null,
          if (a != null) ...{
            'model': modelName,
            'package': a.package.id,
            'version': a.package.version,
            'answered': answered,
          },
          // Phones trust this key for the facts the base signs, and
          // check its answers with it.
          'key': ?facts?.signer?.publicKeyText,
          'signs_answers': facts?.signer != null,
        });
      } else if (req.method == 'GET' &&
          req.uri.path == '/place' &&
          answerer != null) {
        // Only a number: nobody learns who else waits or what they asked.
        final ticket = req.uri.queryParameters['ticket'];
        final phone = req.connectionInfo?.remoteAddress.address;
        res.headers.set('Cache-Control', 'no-store');
        _send(res, 200, {
          'v': baseProtocolVersion,
          'ahead': ticket == null || phone == null
              ? null
              : ahead(phone, ticket),
        });
      } else if (req.method == 'GET' && req.uri.path == '/facts') {
        // All unexpired facts, so phones apply the same conflict rules.
        final all = facts?.all ?? const [];
        if (req.uri.queryParameters['compact'] == '1' && codec != null) {
          final FactSigner? signer = facts?.signer;
          _send(res, 200, {
            'v': baseProtocolVersion,
            'messages': signer == null
                ? codec!.pack(all)
                : await signer.packSigned(codec!, all),
          });
        } else {
          _send(res, 200, {
            'v': baseProtocolVersion,
            'facts': [for (final f in all) f.toJson()],
          });
        }
      } else if (req.method == 'GET' &&
          req.uri.path == '/catalog.json' &&
          library != null) {
        _send(res, 200, library!.catalog());
        // Told once per change, not per request (#59).
        if (library!.keysLeftOut != _keysLeftOut) {
          _keysLeftOut = library!.keysLeftOut;
          if (_keysLeftOut > 0) {
            _log(
              'base_keys_left_out',
              '$_keysLeftOut key statements did not fit in the catalog',
            );
          }
        }
        if (library!.attestationsLeftOut != _attestationsLeftOut) {
          _attestationsLeftOut = library!.attestationsLeftOut;
          if (_attestationsLeftOut > 0) {
            _log(
              'base_attestations_left_out',
              '$_attestationsLeftOut attestations did not fit in the catalog',
            );
          }
        }
        if (library!.statusLeftOut != _statusLeftOut) {
          _statusLeftOut = library!.statusLeftOut;
          if (_statusLeftOut > 0) {
            _log(
              'base_status_left_out',
              '$_statusLeftOut publisher statuses did not fit in the catalog',
            );
          }
        }
      } else if (req.method == 'GET' &&
          _blob.hasMatch(req.uri.path) &&
          library != null) {
        await _sendBlob(req, library!.blob(req.uri.pathSegments.last));
      } else if (req.method == 'POST' &&
          req.uri.path == '/ask' &&
          answerer != null) {
        await _ask(req);
      } else {
        _send(res, 404, {'error': 'not found'});
      }
    } on Object catch (e) {
      // The details stay in this computer's log.
      _log('base_error', e, req);
      _send(res, 500, {'error': 'something went wrong'});
    }
  }

  Future<void> _ask(HttpRequest req) async {
    final phone = req.connectionInfo?.remoteAddress.address ?? '?';
    // Questions whose phone gave up do not count, but one still being
    // read or answered is there: a hard limit for all of them.
    if (_live() >= maxQuestions || _questions.length >= 4 * maxQuestions) {
      req.response.headers.set(HttpHeaders.retryAfterHeader, '30');
      return _refuse(req, 503, _busy);
    }
    if (_live(phone) >= maxQuestionsPerPhone) {
      return _refuse(req, 429, 'one question at a time');
    }
    // The place is taken before the body arrives, so questions sent at
    // the same moment cannot all pass the limits.
    final question = _Question(phone);
    final info = req.connectionInfo;
    if (info != null) {
      final gone =
          _connections[_connKey(info.remoteAddress, info.remotePort)]?.gone;
      if (gone == null) {
        // Every connection is watched until it ends: this one has ended
        // already (the phone sent its question and closed at once).
        question.left = true;
        question.drop();
      } else {
        unawaited(
          gone.then((_) {
            question.left = true;
            _leaveLine(question);
            // On it already: stop the model, the answer goes nowhere.
            // The model is shared with this computer's own Ask page; the
            // queue keeps phones' questions apart, not that page's.
            if (identical(_running, question)) unawaited(answerer?.llm.stop());
          }),
        );
      }
    }
    _questions.add(question);
    try {
      await _answer(req, question);
    } finally {
      _questions.remove(question);
      question.drop();
    }
  }

  static const _busy = 'busy, try again soon';

  Future<void> _answer(HttpRequest req, _Question question) async {
    final res = req.response;
    final Object? j;
    // The question as received: an answer signature covers it.
    final List<int> request;
    try {
      final body = await _readBody(req).timeout(bodyTimeout);
      if (body == null) {
        // Read in part when its size was not given beforehand.
        return await _refuse(
          req,
          413,
          'question too large',
          bodyRead: req.contentLength <= maxBodyBytes,
        );
      }
      request = body;
      j = jsonDecode(utf8.decode(body));
    } on TimeoutException {
      return _refuse(
        req,
        408,
        'question took too long to arrive',
        bodyRead: true,
      );
    } on FormatException {
      return _send(res, 400, {'error': 'not a question'});
    }
    final q = j is Map ? j['question'] : null;
    if (q is! String || q.trim().isEmpty || q.length > _maxQuestionChars) {
      return _send(res, 400, {
        'error': 'question must be 1 to $_maxQuestionChars characters',
      });
    }
    // The browser page sends its language: it decides between
    // Latin-script languages (an English or Spanish question).
    final lang = (j as Map)['lang'];
    // The app sends a new nonce with each question: its answer is signed
    // with it (answer_signing.dart). The browser page sends none.
    final nonce = j['nonce'];
    final answer = GroundedAnswer(
      q.trim(),
      appLang: appTextLang(lang is String ? lang : 'en'),
    );
    // The app and the page send a ticket when they can show their place in
    // line. A phone that cannot is not put far back in it.
    final ticket = j['ticket'];
    if (isAnswerNonce(ticket)) {
      question.ticket = ticket as String;
    } else if (_line.length + (_running == null ? 0 : 1) >=
        maxQuestionsNoPlace) {
      res.headers.set(HttpHeaders.retryAfterHeader, '30');
      return _send(res, 503, {'error': _busy});
    }
    if (!question.left) {
      _line.add(question);
      question.wait(
        maxWait,
        question.ticket == null ? maxWait : longestWait,
        () => _leaveLine(question),
      );
      _next();
    }
    // The page: a ticket and no nonce (an answer to the app is signed and
    // stays as it is; the app has its own patience).
    final alive = question.ticket == null || isAnswerNonce(nonce)
        ? null
        : Timer.periodic(pageKeepAlive, (_) => _keepAlive(res));
    final bool turn;
    try {
      turn = await question.turn;
      if (turn) await _runModel(question, answer);
    } finally {
      alive?.cancel();
    }
    if (!turn && !question.left) {
      // It waited too long. Said now, not when its turn would have come.
      if (!_begun(res)) res.headers.set(HttpHeaders.retryAfterHeader, '30');
      return _send(res, 503, {'error': _busy});
    }
    if (question.left) {
      _log('base_question_left', 'phone closed the connection', req);
      // Ended, so the connection is let go of (HttpServer keeps it open
      // until the response is closed, and it counts for the limit).
      return _close(res);
    }
    answered++;
    await _sendAnswer(
      res,
      {
        // Who signed each source's guide, as this base labels it (#119).
        ...answerToWire(answer, labelOf: library?.labelOf),
        'web': webAnswer(answer, labelOf: library?.labelOf),
      },
      nonce: isAnswerNonce(nonce) ? nonce as String : null,
      request: request,
    );
  }

  /// Has the model answer [question], whose turn it is, then gives the
  /// model to the next one.
  Future<void> _runModel(_Question question, GroundedAnswer answer) async {
    try {
      await answerer!.answer(answer, () {
        // Called as passages are found and as words arrive: nothing
        // after this runs for a phone that left (a stop that came
        // while passages were searched stopped nothing).
        if (question.left) {
          unawaited(answerer!.llm.stop());
          throw const _Left();
        }
      });
    } on _Left {
      // Ended on purpose.
    } finally {
      _running = null;
      _next();
    }
  }

  /// Responses begun with [_keepAlive]: status 200 is sent, so an error
  /// goes into the body, with its `status`.
  final _begunEarly = Expando<bool>();
  bool _begun(HttpResponse res) => _begunEarly[res] ?? false;

  void _keepAlive(HttpResponse res) {
    try {
      // Unbuffered: sent now. Can only be set before the first one.
      if (!_begun(res)) res.bufferOutput = false;
      res.write(' ');
      _begunEarly[res] = true;
    } on Object {
      // The phone has left.
    }
  }

  /// The body, or null when it is larger than [maxBodyBytes]. Not read
  /// at all when its Content-Length says so already.
  Future<List<int>?> _readBody(HttpRequest req) async {
    if (req.contentLength > maxBodyBytes) return null;
    final out = BytesBuilder(copy: false);
    await for (final chunk in req) {
      if (out.length + chunk.length > maxBodyBytes) return null;
      out.add(chunk);
    }
    return out.takeBytes();
  }

  /// Reads and drops the body when it is at most [_readBeforeError]
  /// bytes and arrives within [bodyTimeout]; false (and stops reading)
  /// otherwise. Phones send questions without a length (chunked), so the
  /// size is counted while it arrives.
  Future<bool> _readSmall(HttpRequest req) async {
    if (req.contentLength > _readBeforeError) {
      await req.listen(null).cancel();
      return false;
    }
    var n = 0;
    final done = Completer<bool>();
    late final StreamSubscription<List<int>> sub;
    sub = req.listen(
      (chunk) {
        n += chunk.length;
        if (n > _readBeforeError && !done.isCompleted) done.complete(false);
      },
      onError: (Object _) => done.isCompleted ? null : done.complete(false),
      onDone: () => done.isCompleted ? null : done.complete(true),
      cancelOnError: true,
    );
    final small = await done.future.timeout(
      bodyTimeout,
      onTimeout: () => false,
    );
    if (!small) await sub.cancel();
    return small;
  }

  /// A body up to this size is read before an error, so the phone gets
  /// the error (HTTP reads a body before it can answer).
  static const _readBeforeError = 64 * 1024;

  /// An error for a request whose body was not read (or not to the end):
  /// the connection closes after it. A small body is read first, within
  /// [bodyTimeout], so the error arrives. A large or endless one is not:
  /// the connection just ends, and the phone falls back on its own.
  Future<void> _refuse(
    HttpRequest req,
    int status,
    String error, {
    bool bodyRead = false,
  }) async {
    final res = req.response..persistentConnection = false;
    if (!bodyRead && !await _readSmall(req)) return _close(res);
    _send(res, status, {'error': error});
  }

  static final _blob = RegExp(r'^/blobs/sha256/[0-9a-f]{64}$');

  /// Streams a file, from a byte offset when the phone resumes
  /// (`Range: bytes=N-`): models are gigabytes, Wi-Fi drops.
  Future<void> _sendBlob(HttpRequest req, File? file) async {
    final res = req.response;
    if (file == null || !file.existsSync()) {
      _send(res, 404, {'error': 'not found'});
      return;
    }
    final size = file.lengthSync();
    // Only `bytes=N-` (what the app sends); anything else gets the whole
    // file. At most 18 digits, so the number always fits.
    final range = RegExp(r'^bytes=(\d{1,18})-$')
        .firstMatch(req.headers.value(HttpHeaders.rangeHeader)?.trim() ?? '');
    final from = range == null ? 0 : int.parse(range[1]!);
    if (from > size) {
      res
        ..statusCode = HttpStatus.requestedRangeNotSatisfiable
        ..headers.set(HttpHeaders.contentRangeHeader, 'bytes */$size');
      await _close(res);
      return;
    }
    res.headers
      ..contentType = ContentType.binary
      ..contentLength = size - from
      ..set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (range != null) {
      res.statusCode = HttpStatus.partialContent;
      res.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $from-${size - 1}/$size',
      );
    }
    // Taken now: it is gone once the connection closes.
    final to = req.connectionInfo?.remoteAddress.address;
    try {
      // Chunk by chunk, each with a fresh deadline. When a chunk cannot
      // be sent in time the connection is closed, but flush does not
      // throw: the closed connection shows as no connectionInfo.
      await for (final chunk in file.openRead(from)) {
        res
          ..deadline = sendStall
          ..add(chunk);
        await res.flush();
        if (res.connectionInfo == null) {
          _log('blob_stalled', 'closed after no progress', req);
          return;
        }
      }
      res.deadline = sendStall;
      _closed[res] = true;
      // Sent. The connection may be closed by now, when the phone asked
      // for that (Connection: close, HTTP/1.0): that is not a stall.
      await res.close();
    } on Object catch (e) {
      // The phone went away, or the file could not be read half-way. The
      // headers are sent, so the connection just ends; the phone resumes.
      _log('blob_failed', e, req);
      try {
        (await res.detachSocket(writeHeaders: false)).destroy();
      } on Object {
        // Already closed.
      }
      return;
    }
    try {
      onBlobServed?.call(file.uri.pathSegments.last);
    } on Object catch (e) {
      _log('blob_served_callback', e, req);
    }
    // For whoever runs the base: what was passed on, to whom.
    debugPrint(
      'LYCHNION ${jsonEncode({'event': 'blob_served', 'file': file.uri.pathSegments.last, 'from_byte': from, 'bytes': size - from, 'to': to})}',
    );
  }

  /// An answer, signed with the base key when the phone sent a [nonce]:
  /// the signature covers these exact bytes and the [request] they answer.
  Future<void> _sendAnswer(
    HttpResponse res,
    Map<String, Object?> body, {
    required String? nonce,
    required List<int> request,
  }) async {
    final bytes = utf8.encode(jsonEncode(body));
    final signer = facts?.signer;
    final signature = signer == null || nonce == null
        ? null
        : await signAnswer(signer, nonce: nonce, request: request, body: bytes);
    try {
      if (signature != null) {
        res.headers.set(answerSignatureHeader, signature);
      }
      if (!_begun(res)) res.statusCode = 200;
      res.add(bytes);
    } on StateError {
      // Headers already sent: nothing more can be said.
    }
    unawaited(_close(res));
  }

  void _send(HttpResponse res, int status, Map<String, Object?> body) {
    try {
      if (_begun(res)) {
        res.write(jsonEncode({...body, 'status': status}));
      } else {
        res
          ..statusCode = status
          ..write(jsonEncode(body));
      }
    } on StateError {
      // Headers already sent: nothing more can be said.
    }
    unawaited(_close(res));
  }

  /// Responses closed already: a second close must not set a deadline,
  /// which nothing would clear and which would end the connection while
  /// it serves the next request.
  final _closed = Expando<bool>();

  /// Closes [res]; a phone that went away is not an error. A phone that
  /// does not read the response loses the connection after [sendStall].
  Future<void> _close(HttpResponse res) async {
    if (_closed[res] ?? false) return;
    _closed[res] = true;
    try {
      res.deadline = sendStall;
      await res.close();
    } on Object {
      // The other side went away.
    }
  }

  var _keysLeftOut = 0;
  var _attestationsLeftOut = 0;
  var _statusLeftOut = 0;

  /// For whoever runs the base: what went wrong, on this computer only.
  static void _log(String event, Object error, [HttpRequest? req]) {
    debugPrint(
      'LYCHNION ${jsonEncode({'event': event, 'path': ?req?.uri.path, 'error': '$error'})}',
    );
  }
}

/// Thrown to end an answer whose phone has left.
class _Left implements Exception {
  const _Left();
}

/// A question taken in by the base.
class _Question {
  _Question(this.phone);

  /// The phone's address.
  final String phone;

  /// Random, from the phone: it asks for its place in line with it. Null
  /// from a phone that cannot show its place.
  String? ticket;

  /// Its phone closed the connection.
  var left = false;

  final _turn = Completer<bool>();
  Timer? _silent, _longest;
  void Function()? _tooLong;

  /// True when the model is free for it, false when it lost its place.
  Future<bool> get turn => _turn.future;

  var _dropped = false;

  /// Whether it counts for the limits.
  bool get live => !left && !_dropped;

  /// Starts waiting: [tooLong] is called after [silent] without a sign of
  /// the phone ([stillThere]), and after [longest] in any case.
  void wait(Duration silent, Duration longest, void Function() tooLong) {
    _tooLong = tooLong;
    _silent = Timer(silent, tooLong);
    _longest = Timer(longest, tooLong);
  }

  /// Its phone asked for its place.
  void stillThere(Duration silent) {
    _silent?.cancel();
    _silent = Timer(silent, _tooLong!);
  }

  void _stopTimers() {
    _silent?.cancel();
    _longest?.cancel();
  }

  /// Its turn.
  void begin() {
    _stopTimers();
    _turn.complete(true);
  }

  /// Its place is gone. Nothing for one that had its turn.
  void drop() {
    if (_turn.isCompleted) return;
    _stopTimers();
    _dropped = true;
    _turn.complete(false);
  }
}

/// A server socket that passes on only the connections its stream lets
/// through.
class _LimitedSocket extends StreamView<Socket> implements ServerSocket {
  _LimitedSocket(this._socket, super.stream);

  final ServerSocket _socket;

  @override
  InternetAddress get address => _socket.address;

  @override
  int get port => _socket.port;

  @override
  Future<ServerSocket> close() => _socket.close();
}
