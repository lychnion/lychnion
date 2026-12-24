import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../app/dev_flags.dart' show isDesktop;
import '../app/lang.dart';
import '../ui/help_screen.dart';

/// Settings → "Base": the setup sheet for shelter staff (lychnion#152).
/// Opens its text in the help; a computer can also save it as a PDF to
/// print. Both come with the app, so this works offline.
class BaseSheetTile extends StatelessWidget {
  const BaseSheetTile({super.key});

  /// The sheet's help topic (`help/ja`, `help/en`: 10-base-sheet.md).
  static const topic = 'help-10-base-sheet';

  /// The same text as one A4 page, made by tool/build_base_sheet.py.
  static String asset(String lang) =>
      'assets/help/base-sheet-${lang == 'ja' ? 'ja' : 'en'}.pdf';

  static Future<void> _save(BuildContext context) async {
    final l = context.l10n;
    final from = asset(context.lang);
    final messenger = ScaffoldMessenger.of(context);
    String text;
    try {
      final to = await getSaveLocation(
        suggestedName: 'lychnion-${from.split('/').last}',
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'PDF',
            extensions: ['pdf'],
            uniformTypeIdentifiers: ['com.adobe.pdf'],
          ),
        ],
      );
      if (to == null) return;
      final pdf = await rootBundle.load(from);
      await File(to.path).writeAsBytes(
        pdf.buffer.asUint8List(pdf.offsetInBytes, pdf.lengthInBytes),
        flush: true,
      );
      text = to.path;
    } on Object catch (e) {
      debugPrint('base sheet not saved: $e');
      text = l.downloadsErrorDisk;
    }
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: const Icon(Icons.description_outlined),
      title: Text(l.baseSheet),
      trailing: isDesktop
          ? IconButton(
              tooltip: l.baseSheetSave,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () => _save(context),
            )
          : const Icon(Icons.chevron_right_rounded),
      onTap: () => HelpScreen.open(context, topic: topic),
    );
  }
}
