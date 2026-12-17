// FT-068: primary buttons, selected chips and the active tab pill use the
// shared raised teal finish (RaisedSurface); everything else stays flat.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/core/widgets/buttons/app_button.dart';
import 'package:upprism/core/widgets/cards/raised_surface.dart';
import 'package:upprism/core/widgets/chips/app_chip.dart';
import 'package:upprism/core/widgets/navigation/app_bottom_nav.dart';
import 'package:upprism/core/theme/app_icons.dart';

Widget _host(Widget child) => ProviderScope(
  child: MaterialApp(
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'primary button is raised; outlined, text and disabled are flat',
    (tester) async {
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton.primary(
                label: 'Continue',
                trailingIcon: AppIcons.arrowRight,
                onPressed: () {},
              ),
              AppButton.secondary(label: 'Review answers', onPressed: () {}),
              AppButton.tertiary(label: 'Not now', onPressed: () {}),
              const AppButton.primary(label: 'Disabled', onPressed: null),
            ],
          ),
        ),
      );

      expect(find.byType(RaisedSurface), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Continue'),
          matching: find.byType(RaisedSurface),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(AppIcons.arrowRight), findsOneWidget);
    },
  );

  testWidgets('selected filter chip is raised, unselected is flat', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppFilterChip(
              label: 'Fine Motor',
              selected: true,
              onChanged: (_) {},
            ),
            AppFilterChip(label: 'Sensory', selected: false, onChanged: (_) {}),
          ],
        ),
      ),
    );

    expect(
      find.ancestor(
        of: find.text('Fine Motor'),
        matching: find.byType(RaisedSurface),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.text('Sensory'),
        matching: find.byType(RaisedSurface),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'only the active tab-bar item is a filled pill; inactive labels stay visible',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              bottomNavigationBar: AppBottomNav(
                currentIndex: 1,
                onTap: (_) {},
                items: const [
                  AppBottomNavItem(
                    icon: AppIcons.house,
                    activeIcon: AppIcons.houseFill,
                    label: 'Home',
                  ),
                  AppBottomNavItem(
                    icon: Icons.search,
                    activeIcon: Icons.search,
                    label: 'Activities',
                  ),
                  AppBottomNavItem(
                    icon: Icons.bar_chart_outlined,
                    activeIcon: Icons.bar_chart,
                    label: 'Progress',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(AppBottomNav.pillKey), findsOneWidget);
      // One pill, slid under the selected tab.
      await tester.pumpAndSettle();
      final pill = tester.getRect(find.byKey(AppBottomNav.pillKey));
      expect(pill.contains(tester.getCenter(find.text('Activities'))), isTrue);
      expect(pill.contains(tester.getCenter(find.text('Home'))), isFalse);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Progress'), findsOneWidget);
    },
  );

  testWidgets('the tab-bar pill slides to the new tab', (tester) async {
    Widget bar(int i) => ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          bottomNavigationBar: AppBottomNav(
            currentIndex: i,
            onTap: (_) {},
            items: const [
              AppBottomNavItem(
                icon: AppIcons.house,
                activeIcon: AppIcons.houseFill,
                label: 'Home',
              ),
              AppBottomNavItem(
                icon: Icons.search,
                activeIcon: Icons.search,
                label: 'Activities',
              ),
              AppBottomNavItem(
                icon: Icons.bar_chart_outlined,
                activeIcon: Icons.bar_chart,
                label: 'Progress',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(bar(0));
    await tester.pumpAndSettle();
    final home = tester.getCenter(find.text('Home')).dx;
    final progress = tester.getCenter(find.text('Progress')).dx;
    await tester.pumpWidget(bar(2));
    await tester.pump(const Duration(milliseconds: 100));
    final mid = tester.getRect(find.byKey(AppBottomNav.pillKey)).center.dx;
    expect(mid, greaterThan(home));
    expect(mid, lessThan(progress));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(AppBottomNav.pillKey)).center.dx,
      closeTo(progress, 1),
    );
  });

  testWidgets('the monogram is white on the selected tab, mint otherwise', (
    tester,
  ) async {
    Color fill(int i) {
      final box = tester
          .widgetList<Container>(
            find.ancestor(of: find.text('T'), matching: find.byType(Container)),
          )
          .firstWhere((c) => c.decoration is BoxDecoration);
      return (box.decoration as BoxDecoration).color!;
    }

    Widget bar(int i) => ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          bottomNavigationBar: AppBottomNav(
            currentIndex: i,
            onTap: (_) {},
            items: const [
              AppBottomNavItem(
                icon: AppIcons.house,
                activeIcon: AppIcons.houseFill,
                label: 'Home',
              ),
              AppBottomNavItem(
                icon: AppIcons.user,
                activeIcon: AppIcons.userFill,
                label: 'Profile',
                badge: 'T',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(bar(1));
    await tester.pumpAndSettle();
    expect(fill(1), Colors.white);
    await tester.pumpWidget(bar(0));
    await tester.pumpAndSettle();
    expect(fill(0), isNot(Colors.white));
  });
}
