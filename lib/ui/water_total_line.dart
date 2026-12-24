import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:material_ui/material_ui.dart';

import '../app/lang.dart';
import '../knowledge/grounded_answer.dart';
import '../knowledge/water_total.dart';
import '../l10n/app_localizations.dart';
import 'answer_text.dart';

/// What the app says about an amount of water it calculated ([WaterTotal]).
extension WaterTotalTexts on AppLocalizations {
  /// "3 L × 4 people × 3 days = 36 L", or for one day "… = 12 L a day".
  String waterSum(WaterTotal w) => switch (w.days) {
    final days? => waterTotalSum(w.rate, w.people, days, w.total),
    null => waterTotalPerDay(w.rate, w.people, w.total),
  };

  /// The same in words: screen readers skip or misread × and =.
  String waterSumSpoken(WaterTotal w) => switch (w.days) {
    final days? => waterTotalSumSpoken(w.rate, w.people, days, w.total),
    null => waterTotalPerDaySpoken(w.rate, w.people, w.total),
  };
}

/// App texts in the answer's language (English when the app has none).
AppLocalizations textsFor(GroundedAnswer a) {
  final supported = AppLocalizations.supportedLocales.any(
    (l) => l.languageCode == a.lang,
  );
  return lookupAppLocalizations(Locale(supported ? a.lang : 'en'));
}

/// The AI's text of [a] as shown everywhere: without citation marks and
/// repeated safety lines ([shownAnswer]). Next to an amount the app
/// calculated, also without the AI's own other totals, and without "no
/// answer in the sources", as the app's line is one.
/// [done] is false while words still arrive.
String shownTextOf(GroundedAnswer a, {bool done = true}) =>
    _shown(a, a.text, done: done);

/// Whether to note that the guides cover only a part: by the text as shown,
/// when the app's calculation gives what the AI said was missing.
bool showsGap(GroundedAnswer a) =>
    a.admitsGap &&
    (a.waterTotal == null || GroundedAnswer.gapIn(shownTextOf(a)));

/// What a report of [a] holds: the app's calculation, if any, and the AI's
/// text, both as shown, without a technical error.
String reportTextOf(GroundedAnswer a) {
  final text = _shown(a, a.text.split(answerErrorMark).first).trim();
  final w = a.waterTotal;
  if (w == null) return text;
  final l = textsFor(a);
  return [
    l.waterTotalLabel,
    l.waterSum(w),
    if (text.isNotEmpty) text,
  ].join('\n');
}

String _shown(GroundedAnswer a, String full, {bool done = true}) {
  final text = shownAnswer(full, a.alerts);
  final w = a.waterTotal;
  if (w == null) return text;
  if (a.saysNoSource) return '';
  return w.withoutOtherTotals(
    text,
    a.question,
    a.hits,
    lang: a.lang,
    userRegion: a.userRegion,
    done: done,
  );
}

/// The app's own calculation, set apart from the AI's text below it.
class WaterTotalLine extends StatelessWidget {
  const WaterTotalLine(this.total, {super.key});

  final WaterTotal total;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      container: true,
      label: '${l.waterTotalLabel}\n${l.waterSumSpoken(total)}',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.calculate_outlined, size: 22, color: scheme.onSurface),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.waterTotalLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l.waterSum(total),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Selectable texts that are copied one per line. Flutter joins the texts
/// of a [SelectionArea] without anything between them.
class CopyByLine extends StatefulWidget {
  const CopyByLine({super.key, required this.child});

  final Widget child;

  @override
  State<CopyByLine> createState() => _CopyByLineState();
}

class _CopyByLineState extends State<CopyByLine> {
  final _delegate = _ByLine();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: SelectionContainer(delegate: _delegate, child: widget.child),
  );
}

class _ByLine extends StaticSelectionContainerDelegate {
  @override
  SelectedContent? getSelectedContent() {
    final parts = [
      for (final s in selectables) ?s.getSelectedContent()?.plainText,
    ];
    return parts.isEmpty ? null : SelectedContent(plainText: parts.join('\n'));
  }
}
