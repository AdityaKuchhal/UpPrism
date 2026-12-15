import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Empty device storage, for probes that run before a test sets any.
void mockDeviceStorage() => SharedPreferences.setMockInitialValues({});

/// FT-059: the release accessibility checks for a pumped screen. 48 dp tap
/// targets, a label on every tappable thing, and text contrast.
Future<void> expectAccessible(
  WidgetTester tester, {
  bool contrast = true,
}) async {
  final handle = tester.ensureSemantics();
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  if (contrast) {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }
  handle.dispose();
}
