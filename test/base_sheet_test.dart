import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/app/settings.dart';
import 'package:lychnion/app/settings_screen.dart';
import 'package:lychnion/app/text_delegates.dart';
import 'package:lychnion/base/base_sheet.dart';
import 'package:lychnion/knowledge/app_help.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion/ui/help_screen.dart';
import 'package:material_ui/material_ui.dart';

class _FakeFiles extends FileSelectorPlatform {
  String? path;

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async => path == null ? null : FileSaveLocation(path!);
}

/// The setup sheet for shelter staff (lychnion#152).
void main() {
  final book = HelpBook.open('assets/help/app.help.sqlite');

  Widget app(Widget home, String lang) => MaterialApp(
    key: UniqueKey(), // a new app each time, not the old one's screens
    locale: Locale(lang),
    localizationsDelegates: appTextDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  for (final lang in ['ja', 'en']) {
    final l = lookupAppLocalizations(Locale(lang));
    final source = File('help/$lang/10-base-sheet.md');

    test('$lang: the sheet names buttons as the app does', () {
      final arb = jsonDecode(
        File('lib/l10n/app_$lang.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final texts = {
        for (final e in arb.entries)
          if (!e.key.startsWith('@')) e.value,
      };
      final named = [
        for (final m in RegExp(
          lang == 'ja' ? '「([^」]+)」' : '"([^"]+)"',
        ).allMatches(source.readAsStringSync()))
          m[1]!,
      ];
      expect(named, contains(l.shareOnNetwork));
      expect(named.where((n) => !texts.contains(n)), isEmpty);
    });

    test('$lang: the PDF is one page, made from this text', () {
      final pdf = latin1.decode(
        File(BaseSheetTile.asset(lang)).readAsBytesSync(),
      );
      expect(RegExp(r'/Type\s*/Page\b').allMatches(pdf), hasLength(1));
      // The hash tool/build_base_sheet.py writes. Run
      // `python3 -I tool/build_base_sheet.py` when this fails.
      final hash = sha256.convert([
        ...source.readAsBytesSync(),
        0,
        ...File('tool/build_base_sheet.py').readAsBytesSync(),
      ]);
      expect(pdf, contains('%lychnion-sheet-source $hash'));
    });

    testWidgets('$lang: Settings → Base opens the sheet', (t) async {
      await t.pumpWidget(
        app(
          SettingsScreen(
            settings: AppSettings(),
            downloads: null,
            base: const SizedBox.shrink(),
          ),
          lang,
        ),
      );
      await t.scrollUntilVisible(
        find.text(l.baseSheet),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text(l.baseSheet));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      final screen = t.widget<HelpScreen>(find.byType(HelpScreen));
      expect(screen.topic, BaseSheetTile.topic);

      // That topic, from the bundled help: the title is the link's text.
      final topic = book.topic(BaseSheetTile.topic)!;
      expect(topic.title(lang), l.baseSheet);
      await t.pumpWidget(
        app(HelpScreen(book: book, topic: BaseSheetTile.topic), lang),
      );
      await t.pumpAndSettle();
      expect(find.text(topic.sections.first.inLang(lang).$1), findsOneWidget);
    });

    testWidgets('$lang: a computer saves the PDF', (t) async {
      final before = FileSelectorPlatform.instance;
      final files = _FakeFiles();
      FileSelectorPlatform.instance = files;
      addTearDown(() => FileSelectorPlatform.instance = before);
      final dir = Directory.systemTemp.createTempSync('sheet');
      addTearDown(() => dir.deleteSync(recursive: true));
      final out = File('${dir.path}/sheet.pdf');

      Future<void> save() async {
        // Real file work: wait until the message shows (none on cancel).
        await t.runAsync(() => t.tap(find.byTooltip(l.baseSheetSave)));
        for (var i = 0; i < (files.path == null ? 3 : 100); i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await t.pump();
          if (find.byType(SnackBar).evaluate().isNotEmpty) break;
        }
      }

      await t.pumpWidget(app(const Scaffold(body: BaseSheetTile()), lang));
      await save(); // cancelled
      expect(find.byType(SnackBar), findsNothing);

      files.path = out.path;
      await save();
      expect(
        out.readAsBytesSync(),
        File(BaseSheetTile.asset(lang)).readAsBytesSync(),
      );
      expect(find.text(out.path), findsOneWidget);

      // A place that cannot be written: say so.
      ScaffoldMessenger.of(t.element(find.byType(BaseSheetTile)))
          .removeCurrentSnackBar();
      files.path = '${dir.path}/missing/sheet.pdf';
      await save();
      expect(find.text(l.downloadsErrorDisk), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('$lang: a phone only shows the text', (t) async {
      await t.pumpWidget(app(const Scaffold(body: BaseSheetTile()), lang));
      expect(find.text(l.baseSheet), findsOneWidget);
      expect(find.byTooltip(l.baseSheetSave), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
