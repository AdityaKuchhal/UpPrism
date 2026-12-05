import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/core/widgets/inputs/code_input.dart';

void main() {
  Future<(TextEditingController, List<String>)> pump(
    WidgetTester tester,
  ) async {
    final controller = TextEditingController();
    final completed = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: CodeInput(
                controller: controller,
                onCompleted: completed.add,
              ),
            ),
          ),
        ),
      ),
    );
    return (controller, completed);
  }

  testWidgets('pasting six digits fills every box and completes once', (
    tester,
  ) async {
    final (_, completed) = await pump(tester);
    await tester.enterText(find.byType(TextField), '482913');
    await tester.pump();

    for (final d in '482913'.split('')) {
      expect(find.text(d), findsOneWidget);
    }
    expect(completed, ['482913']);
  });

  testWidgets('non-digits are dropped and input stops at six', (tester) async {
    final (controller, completed) = await pump(tester);
    await tester.enterText(find.byType(TextField), '12a3-4 5678');
    await tester.pump();

    expect(controller.text, '123456');
    expect(completed, ['123456']);
  });

  testWidgets('screen readers hear how many digits are in', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    await tester.enterText(find.byType(TextField), '12');
    await tester.pump();

    expect(find.bySemanticsLabel(RegExp('2 of 6 digits')), findsOneWidget);
    handle.dispose();
  });
}
