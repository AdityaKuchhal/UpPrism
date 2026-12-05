// FT-011: Create account and Sign in fit on a current iPhone without
// scrolling (before any errors show).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/core/widgets/buttons/app_button.dart';
import 'package:upprism/features/auth/presentation/pages/auth_page.dart';

/// Logical size and safe-area insets of the phones we check.
const _phones = {
  'iPhone 16 Pro': (Size(402, 874), EdgeInsets.only(top: 62, bottom: 34)),
  'iPhone 16': (Size(393, 852), EdgeInsets.only(top: 59, bottom: 34)),
};

Future<double> _overflow(
  WidgetTester tester,
  Size size,
  EdgeInsets insets,
  bool signUp,
) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  tester.view.padding = FakeViewPadding(
    top: insets.top * 3,
    bottom: insets.bottom * 3,
  );
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(home: AuthPage(initialIsSignUp: signUp)),
    ),
  );
  await tester.pumpAndSettle();
  final scrollable = tester.state<ScrollableState>(
    find.byType(Scrollable).first,
  );
  return scrollable.position.maxScrollExtent;
}

/// The default test font draws every glyph as a square, which makes text
/// far wider than on a phone. Load the app's real fonts so heights match.
Future<void> _loadFonts() async {
  for (final (family, path) in [
    ('Manrope', 'assets/fonts/Manrope-Variable.ttf'),
    ('Inter', 'assets/fonts/Inter-Variable.ttf'),
  ]) {
    final bytes = File(path).readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  setUpAll(_loadFonts);

  for (final MapEntry(key: name, value: (size, insets)) in _phones.entries) {
    testWidgets('Create account fits on $name without scrolling', (
      tester,
    ) async {
      final extra = await _overflow(tester, size, insets, true);
      expect(extra, 0);
    });

    testWidgets('Sign in fits on $name without scrolling', (tester) async {
      final extra = await _overflow(tester, size, insets, false);
      expect(extra, 0);
    });
  }

  testWidgets('Next moves through every Create account field in order', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AuthPage())),
    );
    await tester.pumpAndSettle();

    EditableText field(String key) => tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(EditableText),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('signup-name')));
    await tester.pump();
    for (final next in ['signup-email', 'signup-password', 'signup-confirm']) {
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(
        field(next).focusNode.hasFocus,
        isTrue,
        reason: 'Next should land on $next',
      );
    }
  });

  for (final (tab, fields, button) in [
    (
      true,
      ['signup-name', 'signup-email', 'signup-password', 'signup-confirm'],
      'Create account',
    ),
    (false, ['signin-email', 'signin-password'], 'Sign in'),
  ]) {
    testWidgets(
      '${tab ? 'Create account' : 'Sign in'}: with the keyboard up, only the last field '
      'scrolls, and it brings the button into view',
      (tester) async {
        // iPhone 16 Pro with the iOS keyboard (336pt) open.
        const keyboard = 336.0;
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(402, 874) * 3;
        tester.view.padding = const FakeViewPadding(
          top: 62 * 3,
          bottom: 34 * 3,
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3);
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(home: AuthPage(initialIsSignUp: tab)),
          ),
        );
        await tester.pumpAndSettle();
        final scroll = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;

        await tester.tap(find.byKey(ValueKey(fields.first)));
        await tester.pumpAndSettle();
        for (final _ in fields.skip(1)) {
          expect(
            scroll.pixels,
            0,
            reason: 'earlier fields should not scroll the page',
          );
          await tester.testTextInput.receiveAction(TextInputAction.next);
          await tester.pumpAndSettle();
        }

        final visibleBottom = 874 - keyboard;
        final buttonRect = tester.getRect(
          find.widgetWithText(AppButton, button),
        );
        expect(buttonRect.bottom, lessThanOrEqualTo(visibleBottom));
        expect(buttonRect.top, greaterThanOrEqualTo(62));
        final lastField = tester.getRect(find.byKey(ValueKey(fields.last)));
        expect(
          lastField.top,
          greaterThanOrEqualTo(62),
          reason: 'the field itself stays visible',
        );
      },
    );
  }
}
