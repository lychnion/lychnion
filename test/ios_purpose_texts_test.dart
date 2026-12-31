import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// iOS shows these texts when it asks for a permission, and Apple checks that
/// they exist when a build is uploaded.
void main() {
  final plist = {
    for (final m in RegExp(
      r'<key>(NS\w+UsageDescription)</key>\s*<string>([^<]*)</string>',
    ).allMatches(File('ios/Runner/Info.plist').readAsStringSync()))
      m[1]!: m[2]!,
  };

  Map<String, String> translated(String language) => {
    for (final m
        in RegExp(r'"(NS\w+UsageDescription)" = "([^"]*)";').allMatches(
          File('ios/Runner/$language.lproj/InfoPlist.strings')
              .readAsStringSync(),
        ))
      m[1]!: m[2]!,
  };

  test('the texts for location and photos are present', () {
    // All but the first are needed because of libraries, see Info.plist.
    expect(
      plist.keys,
      containsAll([
        'NSLocationWhenInUseUsageDescription',
        'NSLocationAlwaysAndWhenInUseUsageDescription',
        'NSPhotoLibraryUsageDescription',
        'NSPhotoLibraryAddUsageDescription',
      ]),
    );
  });

  test('the English texts are the same as in Info.plist', () {
    expect(translated('en'), plist);
  });

  test('every text is translated into Japanese', () {
    final japanese = translated('ja');
    expect(japanese.keys.toSet(), plist.keys.toSet());
    expect(japanese.values, everyElement(isNotEmpty));
  });
}
