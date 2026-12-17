import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// An icon on a font family the app doesn't bundle renders as whatever the
// system finds at that codepoint (on iOS, old emoji).
void main() {
  test('every app icon uses a bundled icon font', () {
    final icons = File('lib/core/theme/app_icons.dart').readAsStringSync();
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final bundled = RegExp(
      r'- family: (\w+)',
    ).allMatches(pubspec).map((m) => m.group(1)).toSet();
    final used = RegExp(
      r"fontFamily: '(\w+)'",
    ).allMatches(icons).map((m) => m.group(1)).toSet();
    expect(used, isNotEmpty);
    expect(bundled.containsAll(used), isTrue, reason: '$used vs $bundled');
  });
}
