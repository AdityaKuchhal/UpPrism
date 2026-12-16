import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upprism/core/widgets/glide_pill.dart';

Widget _host(int index, {bool reduce = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduce),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: SizedBox(
        width: 300,
        height: 40,
        child: GlidePill(
          index: index,
          count: 3,
          child: const ColoredBox(key: ValueKey('pill'), color: Colors.green),
        ),
      ),
    ),
  ),
);

void main() {
  Rect pill(WidgetTester t) => t.getRect(find.byKey(const ValueKey('pill')));

  testWidgets('the front edge leads and the back edge catches up', (t) async {
    await t.pumpWidget(_host(0));
    final start = pill(t);
    await t.pumpWidget(_host(2));
    await t.pump(const Duration(milliseconds: 90));
    final early = pill(t);
    expect(early.right - start.right, greaterThan(early.left - start.left));
    expect(early.width, greaterThan(start.width), reason: 'stretches');
    await t.pumpAndSettle();
    expect(pill(t).left, closeTo(start.left + 200, 0.5));
    expect(pill(t).width, closeTo(start.width, 0.5));
  });

  testWidgets('moving left, the left edge leads', (t) async {
    await t.pumpWidget(_host(2));
    final start = pill(t);
    await t.pumpWidget(_host(0));
    await t.pump(const Duration(milliseconds: 90));
    final early = pill(t);
    expect(start.left - early.left, greaterThan(start.right - early.right));
  });

  testWidgets('jumps straight there with Reduce Motion', (t) async {
    await t.pumpWidget(_host(0, reduce: true));
    final start = pill(t);
    await t.pumpWidget(_host(2, reduce: true));
    await t.pump();
    expect(pill(t).left, closeTo(start.left + 200, 0.5));
  });
}
