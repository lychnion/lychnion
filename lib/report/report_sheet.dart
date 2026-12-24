import 'package:material_ui/material_ui.dart';

import '../app/brand.dart';
import '../app/lang.dart';
import '../knowledge/grounded_answer.dart';
import '../ui/open_link.dart';
import 'answer_report.dart';

/// Reports an AI answer without leaving the app: what is wrong, an
/// optional comment, and everything that will be sent, before it is sent.
class ReportSheet extends StatefulWidget {
  const ReportSheet({
    super.key,
    required this.answer,
    required this.textOf,
    this.send = sendAnswerReport,
  });

  final GroundedAnswer answer;

  /// The answer as the user saw it, given whether the question goes along
  /// (what the app adds from the question then does too).
  final String Function(bool withQuestion) textOf;

  /// For tests; the relay otherwise.
  final Future<ReportResult> Function(AnswerReport) send;

  /// Opens the sheet, in the answer's language.
  static Future<void> open(
    BuildContext context,
    GroundedAnswer answer,
    String Function(bool withQuestion) textOf,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => InLanguage(
      lang: answer.lang,
      child: ReportSheet(answer: answer, textOf: textOf),
    ),
  );

  @override
  State<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<ReportSheet> {
  final _comment = TextEditingController();
  ReportReason? _reason;

  /// Off until the user turns it on: a question can say something private.
  bool _withQuestion = false;
  bool _sending = false;
  ReportResult? _result;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _result = null;
    });
    final a = widget.answer;
    final result = await widget.send(
      AnswerReport(
        reason: _reason!,
        answer: widget.textOf(_withQuestion),
        lang: a.lang,
        fromBase: a.answeredBy != null,
        question: _withQuestion ? a.question : null,
        comment: _comment.text,
        sources: reportSources(a),
      ),
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      // Above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l.reportTitle,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_result == ReportResult.sent)
              ..._done(context)
            else
              ..._form(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _done(BuildContext context) {
    final l = context.l10n;
    return [
      Semantics(
        liveRegion: true,
        child: Text(l.reportSent, style: Theme.of(context).textTheme.bodyLarge),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(l.close),
      ),
    ];
  }

  List<Widget> _form(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final sources = reportSources(widget.answer);
    return [
      Text(l.reportWhat, style: theme.textTheme.titleSmall),
      RadioGroup<ReportReason>(
        groupValue: _reason,
        onChanged: (r) {
          if (!_sending) setState(() => _reason = r);
        },
        child: Column(
          children: [
            for (final r in ReportReason.values)
              RadioListTile<ReportReason>(
                contentPadding: EdgeInsets.zero,
                value: r,
                title: Text(switch (r) {
                  ReportReason.harmful => l.reportHarmful,
                  ReportReason.wrong => l.reportWrong,
                  ReportReason.other => l.reportOther,
                }),
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _comment,
        enabled: !_sending,
        minLines: 2,
        maxLines: 5,
        maxLength: AnswerReport.maxComment,
        decoration: InputDecoration(
          labelText: l.reportComment,
          helperText: l.reportCommentHint,
          helperMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.reportWithQuestion),
        subtitle: Text(l.reportWithQuestionHint),
        value: _withQuestion,
        onChanged: _sending ? null : (v) => setState(() => _withQuestion = v),
      ),
      const SizedBox(height: 8),
      Text(l.reportPreview, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_withQuestion) ...[
                Text(l.reportQuestionLabel, style: muted),
                Text(widget.answer.question),
                const SizedBox(height: 8),
              ],
              Text(l.reportAnswerLabel, style: muted),
              Text(widget.textOf(_withQuestion)),
              if (sources.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(l.answerSources, style: muted),
                Text(sources.join('\n')),
              ],
              const SizedBox(height: 8),
              Text(l.reportAlso, style: muted),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Text(l.reportHow, style: muted),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: Text(l.privacyPolicy),
          onPressed: () => openLink(context, Brand.privacyUrl(context.lang)),
        ),
      ),
      if (_result case final r? when r != ReportResult.sent)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              switch (r) {
                ReportResult.offline => l.reportOffline,
                ReportResult.refused => l.reportRefused,
                _ => l.reportFailed,
              },
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ),
      if (_sending)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(l.reportSendingHint, style: muted),
          ),
        ),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              // Closing does not call back what is on its way.
              child: Text(_sending ? l.close : l.cancel),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: _reason == null || _sending ? null : _send,
              child: Text(_sending ? l.reportSending : l.reportSend),
            ),
          ),
        ],
      ),
    ];
  }
}
