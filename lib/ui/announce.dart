import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Has TalkBack or VoiceOver say [message] now, for changes people can't
/// see (an answer arrived, a guided-tour step moved on).
void announce(BuildContext context, String message) {
  if (message.isEmpty) return;
  unawaited(
    SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      Directionality.maybeOf(context) ?? TextDirection.ltr,
    ),
  );
}

/// When to say the place in a base's line aloud: the first one at once,
/// then changes, but not more often than [every], so a line that moves
/// fast does not talk over everything else. One that waited to be said is
/// said later if it still holds: ask again with each update.
class PlaceTeller {
  PlaceTeller({this.every = const Duration(seconds: 10)});

  final Duration every;
  int? _said;
  Duration _at = Duration.zero;

  /// Whether to say [ahead] now; [now] is the time waited so far. A
  /// question answered at once (0 from the start) needs no words.
  bool due(int ahead, Duration now) {
    if (ahead == _said || (_said == null && ahead == 0)) return false;
    if (_said != null && ahead > 0 && now - _at < every) return false;
    _said = ahead;
    _at = now;
    return true;
  }
}
