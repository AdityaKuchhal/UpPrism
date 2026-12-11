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

Widget _host(Widget child) => ProviderScope(
      child: MaterialApp(home: Scaffold(body: Center(child: child))),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('primary button is raised; outlined, text and disabled are flat', (tester) async {
    await tester.pumpWidget(_host(Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppButton.primary(
          label: 'Continue',
          trailingIcon: Icons.arrow_forward,
          onPressed: () {},
        ),
        AppButton.secondary(label: 'Review answers', onPressed: () {}),
        AppButton.tertiary(label: 'Not now', onPressed: () {}),
        const AppButton.primary(label: 'Disabled', onPressed: null),
      ],
    )));

    expect(find.byType(RaisedSurface), findsOneWidget);
    expect(
      find.ancestor(of: find.text('Continue'), matching: find.byType(RaisedSurface)),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
  });

  testWidgets('selected filter chip is raised, unselected is flat', (tester) async {
    await tester.pumpWidget(_host(Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppFilterChip(label: 'Fine Motor', selected: true, onChanged: (_) {}),
        AppFilterChip(label: 'Sensory', selected: false, onChanged: (_) {}),
      ],
    )));

    expect(
      find.ancestor(of: find.text('Fine Motor'), matching: find.byType(RaisedSurface)),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: find.text('Sensory'), matching: find.byType(RaisedSurface)),
      findsNothing,
    );
  });

  testWidgets('only the active tab-bar item is a filled pill; inactive labels stay visible',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          bottomNavigationBar: AppBottomNav(
            currentIndex: 1,
            onTap: (_) {},
            items: const [
              AppBottomNavItem(icon: Icons.home_outlined, activeIcon: Icons.home, label: 'Home'),
              AppBottomNavItem(icon: Icons.search, activeIcon: Icons.search, label: 'Activities'),
              AppBottomNavItem(icon: Icons.bar_chart_outlined, activeIcon: Icons.bar_chart, label: 'Progress'),
            ],
          ),
        ),
      ),
    ));

    expect(find.byKey(AppBottomNav.pillKey), findsOneWidget);
    expect(
      find.ancestor(of: find.text('Activities'), matching: find.byKey(AppBottomNav.pillKey)),
      findsOneWidget,
    );
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Progress'), findsOneWidget);
  });
}
