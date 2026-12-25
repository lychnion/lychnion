/// Trusting a base's notices in person (lychnion/lychnion#63).
///
/// A `lychnion://base` link from the base's QR code and one from a web page
/// or a message look the same to the app. So a link only connects; the
/// base's notices count as official once the user compared the key's code
/// (base_key_code.dart) with the one on the base's screen. Trusted bases
/// are listed in Settings, where the user can remove them. Trust ends by
/// itself after TrustList.trustLasts (lychnion/lychnion#120).
library;

import 'package:material_ui/material_ui.dart';

import '../app/lang.dart';
import '../app/settings.dart';
import '../facts/fact_store.dart';
import '../facts/signing.dart';
import 'base_checks.dart';
import 'base_key_code.dart';
import 'base_link.dart';

/// The user's answer to [confirmBase]: connect, and whether they compared
/// the code and trust the base's notices.
typedef BaseConsent = ({bool trust});

/// The comparison code, large and easy to read aloud.
class BaseKeyCodeText extends StatelessWidget {
  const BaseKeyCodeText(this.code, {super.key, this.large = false});

  final String code;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SelectableText(
      code,
      // Read out group by group, not as one word.
      semanticsLabel: code.split('').join(' '),
      style:
          (large ? theme.textTheme.displaySmall : theme.textTheme.headlineSmall)
              ?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
    );
  }
}

/// Asks before connecting to a base from a link or found on the Wi-Fi;
/// null when the user cancels. A link with a key also shows the key's
/// code: only when the user ticks that it matches the base's screen are
/// its notices trusted ([trustBaseKey]).
///
/// [found]: picked from the list of bases on the Wi-Fi, not a scanned code
/// or a link. Anyone on the Wi-Fi can announce any name, so the text asks to
/// check the base's screen and says what it takes to trust its notices.
Future<BaseConsent?> confirmBase(
  BuildContext context,
  BaseLink link, {
  bool found = false,
}) => showDialog<BaseConsent>(
  context: context,
  builder: (_) => _ConfirmBaseDialog(link, found: found),
);

class _ConfirmBaseDialog extends StatefulWidget {
  const _ConfirmBaseDialog(this.link, {required this.found});

  final BaseLink link;
  final bool found;

  @override
  State<_ConfirmBaseDialog> createState() => _ConfirmBaseDialogState();
}

class _ConfirmBaseDialogState extends State<_ConfirmBaseDialog> {
  var _trust = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final link = widget.link;
    final address = link.url.replaceFirst('http://', '');
    final code = baseKeyCode(link.key);
    return AlertDialog(
      icon: const Icon(Icons.cell_tower_rounded),
      title: Text(l.baseConnectTo(link.name ?? l.baseThisBase)),
      // The title scrolls too: a long name or large text would push the
      // buttons off a small screen.
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.found) ...[
            Text(l.baseConnectFoundBody(address)),
            const SizedBox(height: 12),
            Text(l.baseScanToTrust),
          ] else
            Text(l.baseConnectBody(address)),
          if (code != null) ...[
            const SizedBox(height: 16),
            Text(l.baseKeyCodeLabel),
            const SizedBox(height: 4),
            BaseKeyCodeText(code),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _trust,
              onChanged: (v) => setState(() => _trust = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(l.baseTrustCodeMatches),
              subtitle: Text(l.baseTrustCodeHint),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop<BaseConsent>(context, (
            trust: code != null && _trust,
          )),
          child: Text(l.baseConnect),
        ),
      ],
    );
  }
}

String _day(BuildContext context, DateTime t) =>
    MaterialLocalizations.of(context).formatShortDate(t.toLocal());

/// What to tell the user about the time of the base [key]: that its trust
/// ends soon or has ended, and to scan its QR code again; null when there
/// is nothing to say. There is no button to compare the code from memory:
/// away from the base, a tap would renew a stolen key
/// (lychnion/lychnion#120).
String? baseTrustReminder(
  BuildContext context,
  TrustList trust,
  TrustedKey key,
) {
  final l = context.l10n;
  if (key.ended) return l.baseTrustEnded(key.name);
  final end = trust.endsSoon(key.keyText);
  return end == null ? null : l.baseTrustEndsSoon(key.name, _day(context, end));
}

/// Name of the Settings page's route.
const settingsRoute = 'settings';

/// Shows [text] about the trusted bases, with a button to Settings, where
/// they are listed. Goes away by itself, and does not open Settings on top
/// of Settings.
void showBaseNotice(
  BuildContext context,
  String text, {
  required VoidCallback onSettings,
}) => ScaffoldMessenger.of(context).showSnackBar(
  SnackBar(
    content: Text(text),
    duration: const Duration(seconds: 15),
    // With an action it would stay until tapped; that is only wanted with
    // a screen reader, where 15 seconds are short.
    persist: MediaQuery.accessibleNavigationOf(context),
    showCloseIcon: true,
    action: SnackBarAction(
      label: context.l10n.settings,
      onPressed: () {
        Route<void>? top;
        Navigator.of(context).popUntil((r) {
          top = r;
          return true; // Only looks: closes nothing.
        });
        if (top?.settings.name != settingsRoute) onSettings();
      },
    ),
  ),
);

/// The code of [key], small, read out letter by letter: it tells apart two
/// bases with the same name.
Widget _smallCode(TrustedKey key) {
  final code = baseKeyCode(key.keyText) ?? key.id;
  return Text(code, semanticsLabel: code.split('').join(' '));
}

/// Settings: the bases whose code was compared, each with its code, the day
/// it was compared and a button to remove it. Bases whose trust ended stay
/// until removed. Nothing when there are none.
class TrustedBasesList extends StatelessWidget {
  const TrustedBasesList({
    super.key,
    required this.facts,
    required this.settings,
  });

  final FactStore facts;
  final AppSettings settings;

  Future<void> _remove(BuildContext context, TrustedKey key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) {
        final l = c.l10n;
        return AlertDialog(
          title: Text(l.baseRemoveTitle(key.name)),
          scrollable: true,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Two bases may have the same name.
              _smallCode(key),
              const SizedBox(height: 12),
              Text(l.baseRemoveBody),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l.baseRemove),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    try {
      await removeBase(key, facts: facts, settings: settings);
    } on Object catch (e) {
      debugPrint('base not removed: $e');
      // Only its notices are left on disk: unconfirmed at the next start.
      if (!context.mounted || !(facts.trust?.holds(key.id) ?? false)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.baseRemoveFailed(key.name))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final trust = facts.trust;
    if (trust == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: trust,
      builder: (context, _) {
        final keys = trust.keysOf(TrustedKeyKind.base);
        if (keys.isEmpty) return const SizedBox.shrink();
        final l = context.l10n;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                l.baseTrustedTitle,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            for (final k in keys)
              ListTile(
                leading: Icon(
                  k.ended
                      ? Icons.gpp_maybe_outlined
                      : Icons.verified_user_outlined,
                ),
                title: Text(k.name),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _smallCode(k),
                    if (k.compared case final at?)
                      Text(l.baseCompared(_day(context, at))),
                    if (baseTrustReminder(context, trust, k) case final r?)
                      Text(r),
                  ],
                ),
                trailing: IconButton(
                  tooltip: l.baseRemove,
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => _remove(context, k),
                ),
              ),
          ],
        );
      },
    );
  }
}
