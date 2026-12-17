// The bottom tab bar must not overflow at large accessibility text sizes:
// all four tabs stay on screen and tappable, and the bar is unchanged at the
// default size.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/core/widgets/navigation/app_bottom_nav.dart';
import 'package:upprism/core/theme/app_icons.dart';

const _items = [
  AppBottomNavItem(
    icon: AppIcons.house,
    activeIcon: AppIcons.houseFill,
    label: 'Home',
  ),
  AppBottomNavItem(
    icon: Icons.extension_outlined,
    activeIcon: Icons.extension,
    label: 'Activities',
  ),
  AppBottomNavItem(
    icon: Icons.trending_up_outlined,
    activeIcon: Icons.trending_up,
    label: 'Progress',
  ),
  AppBottomNavItem(
    icon: AppIcons.user,
    activeIcon: AppIcons.userFill,
    label: 'Profile',
  ),
];

// iPhone 16 Pro logical size.
const _screen = Size(393, 852);

Future<List<int>> _pumpNav(
  WidgetTester tester,
  double scale, {
  int currentIndex = 0,
}) async {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final taps = <int>[];
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: AppBottomNav(
            currentIndex: currentIndex,
            items: _items,
            onTap: taps.add,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return taps;
}

void main() {
  testWidgets(
    'default text size: bar stays 62pt tall, 14pt above the safe area',
    (tester) async {
      await _pumpNav(tester, 1.0);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(AppBottomNav)).height, 62 + 14);
    },
  );

  // 2.35 ≈ iOS accessibility-large, 3.12 ≈ the largest accessibility size.
  for (final scale in [2.0, 2.35, 3.12]) {
    for (final selected in [0, 1, 3]) {
      testWidgets(
        'text scale $scale, tab $selected selected: no overflow, all tabs reachable',
        (tester) async {
          final taps = await _pumpNav(tester, scale, currentIndex: selected);
          expect(tester.takeException(), isNull);

          for (var i = 0; i < _items.length; i++) {
            final label = find.text(_items[i].label);
            expect(label, findsOneWidget);
            final rect = tester.getRect(label);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(_screen.width));

            final target = tester.getSize(
              find.ancestor(of: label, matching: find.byType(InkWell)).first,
            );
            expect(target.width, greaterThanOrEqualTo(44));
            expect(target.height, greaterThanOrEqualTo(44));

            await tester.tap(label);
          }
          expect(taps, [0, 1, 2, 3]);
        },
      );
    }
  }
}
