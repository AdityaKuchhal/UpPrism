// Hold and drag the tab bar: the pill follows the finger and the tab only
// changes on release, to the nearest tab.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/core/widgets/navigation/app_bottom_nav.dart';
import 'package:upprism/core/theme/app_icons.dart';

class _Shell extends StatefulWidget {
  final List<int> taps;
  const _Shell(this.taps);

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int index = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: AppBottomNav(
      currentIndex: index,
      onTap: (i) {
        widget.taps.add(i);
        setState(() => index = i);
      },
      items: const [
        AppBottomNavItem(
          icon: AppIcons.house,
          activeIcon: AppIcons.houseFill,
          label: 'Home',
        ),
        AppBottomNavItem(
          icon: Icons.book_outlined,
          activeIcon: Icons.book,
          label: 'Activities',
        ),
        AppBottomNavItem(
          icon: Icons.bar_chart_outlined,
          activeIcon: Icons.bar_chart,
          label: 'Progress',
        ),
        AppBottomNavItem(
          icon: AppIcons.user,
          activeIcon: AppIcons.userFill,
          label: 'Profile',
        ),
      ],
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<List<int>> open(WidgetTester tester) async {
    final taps = <int>[];
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(home: _Shell(taps))),
    );
    await tester.pumpAndSettle();
    return taps;
  }

  double pillX(WidgetTester t) =>
      t.getCenter(find.byKey(AppBottomNav.pillKey)).dx;
  double labelX(WidgetTester t, String s) => t.getCenter(find.text(s)).dx;

  testWidgets('the pill follows the finger; the tab changes on release', (
    tester,
  ) async {
    final taps = await open(tester);
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(AppBottomNav.pillKey)),
    );
    final step = (labelX(tester, 'Progress') - labelX(tester, 'Home')) / 8;
    for (var i = 0; i < 8; i++) {
      await g.moveBy(Offset(step, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(pillX(tester), closeTo(labelX(tester, 'Progress'), 12));
    expect(taps, isEmpty, reason: 'nothing changes mid-drag');
    // Hold still so the release carries no flick.
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await tester.pumpAndSettle();
    expect(taps, [2]);
    expect(pillX(tester), closeTo(labelX(tester, 'Progress'), 1));
  });

  testWidgets('released back where it started, nothing changes', (
    tester,
  ) async {
    final taps = await open(tester);
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(AppBottomNav.pillKey)),
    );
    await g.moveBy(const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await g.moveBy(const Offset(-30, 0));
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await tester.pumpAndSettle();
    expect(taps, isEmpty);
    expect(pillX(tester), closeTo(labelX(tester, 'Home'), 1));
  });

  testWidgets('dragging past the end stays inside the bar', (tester) async {
    await open(tester);
    final bar = tester.getRect(find.byType(AppBottomNav));
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(AppBottomNav.pillKey)),
    );
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(-40, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final pill = tester.getRect(find.byKey(AppBottomNav.pillKey));
    // Lifted pill grows 6%, so allow that much past the inner edge.
    expect(pill.left, greaterThan(bar.left));
    await g.up();
    await tester.pumpAndSettle();
    expect(pillX(tester), closeTo(labelX(tester, 'Home'), 1));
  });

  testWidgets('a tap still switches tabs', (tester) async {
    final taps = await open(tester);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(taps, [3]);
  });
}
