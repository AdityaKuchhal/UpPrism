import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upprism/core/widgets/spring_pill.dart';

Widget _host(int index, {bool reduce = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduce),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: SizedBox(
        width: 400,
        height: 40,
        child: SpringPill(
          index: index,
          count: 4,
          child: const ColoredBox(key: ValueKey('pill'), color: Colors.green),
        ),
      ),
    ),
  ),
);

void main() {
  Rect pill(WidgetTester t) => t.getRect(find.byKey(const ValueKey('pill')));

  testWidgets('overshoots a middle slot and settles on it', (t) async {
    await t.pumpWidget(_host(0));
    final start = pill(t).left;
    await t.pumpWidget(_host(2));
    var furthest = start;
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
      furthest = pill(t).left > furthest ? pill(t).left : furthest;
    }
    expect(furthest, greaterThan(start + 200), reason: 'overshoot');
    await t.pumpAndSettle();
    expect(pill(t).left, closeTo(start + 200, 0.5));
  });

  testWidgets('at the end it squashes instead of leaving the row', (t) async {
    await t.pumpWidget(_host(0));
    final row = t.getRect(find.byType(SpringPill));
    await t.pumpWidget(_host(3));
    var narrowest = 100.0;
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(pill(t).right, lessThanOrEqualTo(row.right + 0.01));
      narrowest = pill(t).width < narrowest ? pill(t).width : narrowest;
    }
    expect(narrowest, lessThan(100), reason: 'squash');
    await t.pumpAndSettle();
    expect(pill(t).width, closeTo(100, 0.5));
  });

  testWidgets('jumps straight there with Reduce Motion', (t) async {
    await t.pumpWidget(_host(0, reduce: true));
    final start = pill(t).left;
    await t.pumpWidget(_host(2, reduce: true));
    await t.pump();
    expect(pill(t).left, closeTo(start + 200, 0.5));
  });
}
