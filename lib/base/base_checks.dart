import 'package:flutter/foundation.dart' show debugPrint;

import '../app/settings.dart';
import '../facts/fact_store.dart';
import '../facts/signing.dart';
import '../knowledge/grounded_answer.dart';
import 'answer_signing.dart' show BadAnswerSignature;
import 'base_client.dart';

/// What the phone made of a base's key (from its /info).
enum BaseKeyCheck {
  /// No key from a link: answers and downloads are used (checked by
  /// signature anyway), but the base's facts stay unverified.
  notPinned,

  /// Another key than the link's: someone else at that address. The
  /// phone does not connect.
  mismatch,

  /// The link's key, but its code was not compared in person yet: the
  /// phone connects, and the base's facts stay unverified.
  pinned,

  /// The link's key, and the user compared its code in person: the base's
  /// facts are trusted.
  trusted;

  /// Whether the phone connects to the base.
  bool get connects => this != mismatch;

  /// The event the phone logs.
  String get logEvent => switch (this) {
    notPinned => 'base_key_not_pinned',
    mismatch => 'base_key_mismatch',
    pinned => 'base_key_pinned',
    trusted => 'base_key_trusted',
  };
}

/// Checks the key a base sent against the one from its link ([pinned]).
///
/// A link can come from the base's QR code or from a web page or message,
/// and the app cannot tell which (lychnion/lychnion#63). So a matching key
/// only confirms that this is the computer the link named; its facts are
/// trusted only when [trust] holds the key already, which happens after
/// the user compared its code ([trustBaseKey]).
BaseKeyCheck checkBaseKey(
  Map<String, dynamic> info, {
  required String? pinned,
  TrustList? trust,
}) {
  if (pinned == null) return BaseKeyCheck.notPinned;
  final key = info['key'];
  if (key is! String || key != pinned) return BaseKeyCheck.mismatch;
  return trust?.trustsKey(pinned) ?? false
      ? BaseKeyCheck.trusted
      : BaseKeyCheck.pinned;
}

/// The user compared the code of [keyText] with the one on the base's
/// screen: its signed facts are trusted from now on, and facts pulled
/// before are checked again. Returns false for a malformed key.
Future<bool> trustBaseKey(
  String keyText, {
  required String name,
  required FactStore facts,
}) async {
  final trust = facts.trust;
  if (trust == null) return false;
  final id = await trust.add(keyText, name);
  if (id == null) return false;
  await facts.reverify();
  return true;
}

/// The user removed the base [key]: this device no longer trusts it, the
/// notices it signed are deleted, and it is disconnected when it is the
/// base in use (lychnion/lychnion#120). Guides from it stay: their
/// publishers signed them.
///
/// The key is not trusted any more even when a file cannot be written;
/// then this throws, and a base whose removal could not be saved is still
/// listed, as ended, to try again (TrustList.remove). If the app stops
/// halfway, the base is still listed too, or what is left of its notices is
/// unconfirmed at the next start (FactStore.load).
Future<void> removeBase(
  TrustedKey key, {
  required FactStore facts,
  required AppSettings settings,
}) async {
  try {
    if (settings.usesBaseKey(key.keyText)) {
      await settings.setBase(null);
    }
    await facts.removeKey(key.id, name: key.name);
  } finally {
    try {
      await facts.trust?.remove(key.id);
    } finally {
      // Those that arrived while the key was still trusted.
      await facts.removeKey(key.id, name: key.name);
    }
  }
}

/// The base's answer to [question], or null when the base failed
/// (network, timeout, not the protocol, a bad signature): the phone then
/// answers with its own model. [onError] gets the reason, for the log.
///
/// [pinnedKey] is the key from the base's link that matched its /info
/// when the phone connected. Without one the answer is unchecked: its
/// signature would only prove it came from whoever sent that /info.
/// [keyTrusted] says whether the user compared that key's code with the
/// base's screen; until then the answer is unchecked too: a link from a
/// web page can name any computer, and the signature only proves it is
/// that one (lychnion/lychnion#63).
///
/// [signedKey] is the pinned key whose base signed before: then an answer
/// without a signature is refused too. [onSigned] is called when the
/// answer was signed by [pinnedKey], to remember that.
Future<GroundedAnswer?> answerFromBase(
  BaseClient base,
  String question, {
  required String? pinnedKey,
  bool keyTrusted = true,
  String? signedKey,
  void Function(String pinnedKey)? onSigned,
  void Function(int ahead)? onPlace,
  Future<void>? leave,
  void Function(Object error)? onError,
}) async {
  final GroundedAnswer a;
  try {
    a = await base.ask(
      question,
      pinnedKey: pinnedKey,
      requireSignature: pinnedKey != null && signedKey == pinnedKey,
      onPlace: onPlace,
      leave: leave,
    );
  } on Object catch (e) {
    onError?.call(e);
    return null;
  }
  if (pinnedKey != null && !a.baseUnsigned) onSigned?.call(pinnedKey);
  return a
    ..answeredBy = base.name
    ..baseUnchecked = pinnedKey == null || !keyTrusted;
}

/// Why there is no answer from the base, where the phone says so.
enum BaseFailure {
  /// The answer's signature was wrong or missing.
  refused,

  /// The base has too many questions, or this one waited too long.
  busy,

  /// Another question from this address is not finished yet.
  oneQuestion,

  /// The person stopped waiting.
  left,

  /// Anything else: not reachable, no answer in time, not a base.
  unreachable;

  static BaseFailure of(Object error) => switch (error) {
    BadAnswerSignature() => refused,
    BaseBusy(:final oneQuestion) =>
      oneQuestion ? BaseFailure.oneQuestion : busy,
    BaseLeft() => left,
    _ => unreachable,
  };
}

/// What the Ask page gets from the base: its answer, or why there is none.
typedef BaseReply = ({GroundedAnswer? answer, BaseFailure? failure});

/// [answerFromBase] as the Ask page calls it: [settings] knows whether
/// the base signs (from its QR code or an earlier answer) and remembers
/// when it does: that is saved before the answer is given, and a save that
/// fails does not cost the answer. [userRegion]: where this phone is.
Future<BaseReply> askBase(
  BaseClient base,
  String question, {
  required String? pinnedKey,
  required AppSettings? settings,
  bool keyTrusted = true,
  required Future<String> Function() userRegion,
  void Function(int ahead)? onPlace,
  Future<void>? leave,
  void Function(Object error)? onError,
}) async {
  BaseFailure? failure;
  Future<void>? saved;
  final answer = await answerFromBase(
    base,
    question,
    pinnedKey: pinnedKey,
    keyTrusted: keyTrusted,
    signedKey: settings?.baseSignedKey,
    onSigned: (key) => saved = settings?.setBaseSigned(key),
    onPlace: onPlace,
    leave: leave,
    onError: (e) {
      failure = BaseFailure.of(e);
      onError?.call(e);
    },
  );
  try {
    await saved;
  } on Object catch (e) {
    // Still remembered until the app closes. After a restart, the next
    // signed answer saves it again.
    debugPrint('not saved that the base signs: $e');
  }
  // The phone's own region, never the base's word: it tells which sources
  // are from abroad.
  answer?.userRegion = await userRegion();
  return (answer: answer, failure: failure);
}
