import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lychnion/knowledge/app_help.dart';
import 'package:lychnion/l10n/app_localizations.dart';
import 'package:lychnion/ui/help_screen.dart';
import 'package:lychnion/app/text_delegates.dart';

void main() {
  // Built by tool/build_help.py from help/.
  final book = HelpBook.open('assets/help/app.help.sqlite');

  Widget app(Widget child, {String locale = 'ja'}) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: appTextDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );

  test('every topic has its title and sections in both languages', () {
    expect(book.topics, hasLength(10));
    for (final t in book.topics) {
      expect(t.titles.keys, containsAll(['ja', 'en']), reason: t.id);
      expect(t.sections, isNotEmpty, reason: t.id);
      for (final s in t.sections) {
        expect(s.texts.keys, containsAll(['ja', 'en']), reason: t.id);
      }
    }
  });

  test('search works without the AI, in both languages', () {
    expect(book.search('共有するには', 'ja').first.$1.id, 'help-06-share-nearby');
    expect(book.search('ベース 名前', 'ja').first.$1.id, 'help-05-base');
    expect(
      book.search('give maps to another phone', 'en').first.$1.id,
      'help-06-share-nearby',
    );
    // Removing a harmful publisher or base (lychnion/lychnion#124).
    for (final (q, lang, heading) in [
      ('発行元を削除するには？', 'ja', '発行元を削除するには？'),
      ('有害な QR コード', 'ja', '発行元や QR コードが有害なときは？'),
      ('ベースを使うのをやめる', 'ja', 'ベースを使うのをやめるには？'),
      ('remove a publisher', 'en', 'How do I remove a publisher?'),
      ('harmful QR code', 'en', 'What if a publisher or a QR code is harmful?'),
      ('stop using a base', 'en', 'How do I stop using a base?'),
    ]) {
      expect(book.search(q, lang).first.$2.inLang(lang).$1, heading);
    }
    expect(book.search('xyzzy', 'en'), isEmpty);
  });

  testWidgets('the list, a search, and a topic', (t) async {
    await t.pumpWidget(app(HelpScreen(book: book)));
    expect(find.text('ヘルプ'), findsOneWidget);
    expect(find.text('はじめに'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'テザリング');
    await t.pumpAndSettle();
    expect(find.textContaining('テザリング'), findsWidgets);

    await t.pumpWidget(
      app(
        HelpScreen(book: book, topic: 'help-05-base'),
        locale: 'en',
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Base'), findsOneWidget);
    expect(find.text('What is a base?'), findsOneWidget);
    expect(find.text('All help'), findsOneWidget);
  });
}
