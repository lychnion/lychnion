import 'package:material_ui/material_ui.dart';

import '../app/lang.dart';
import '../knowledge/grounded_answer.dart';
import '../knowledge/water_total.dart';
import '../l10n/app_localizations.dart';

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

/// What a report of [a] holds when the app calculated it: the sum, with its
/// people and days, only when the question goes along too.
String? waterReport(GroundedAnswer a, {required bool withQuestion}) {
  final w = a.waterTotal;
  if (w == null) return null;
  final l = textsFor(a);
  return [
    l.waterTotalLabel,
    if (withQuestion) l.waterSum(w),
    a.waterPassage!.textIn(a.lang),
  ].join('\n');
}

/// The app's own calculation, above the passage its figure is from.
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
              // One text, so that a copy has the line break.
              child: SelectionArea(
                child: Text.rich(
                  TextSpan(
                    text: '${l.waterTotalLabel}\n',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                    ),
                    children: [
                      TextSpan(
                        text: l.waterSum(total),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
