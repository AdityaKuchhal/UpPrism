import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/onboarding/presentation/providers/onboarding_provider.dart';

import '../widgets/navigation/app_bottom_nav.dart';

/// Scaffold for the authenticated+onboarded StatefulShellRoute — one
/// persistent bottom nav bar (Home/Activities/Progress/Profile, Frontend Spec v3), each tab
/// keeping its own navigation stack via [StatefulNavigationShell].
class AppShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  static const _items = [
    AppBottomNavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home,
      label: 'Home',
    ),
    AppBottomNavItem(
      icon: CupertinoIcons.book,
      activeIcon: CupertinoIcons.book_fill,
      label: 'Activities',
    ),
    AppBottomNavItem(
      icon: CupertinoIcons.chart_bar,
      activeIcon: CupertinoIcons.chart_bar_fill,
      iconBuilder: _bars,
      label: 'Progress',
    ),
    AppBottomNavItem(
      icon: Icons.person_outline,
      activeIcon: Icons.person,
      label: 'Profile',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(childNotifierProvider)?.name.trim() ?? '';
    final items = [
      ..._items.take(3),
      AppBottomNavItem(
        icon: _items[3].icon,
        activeIcon: _items[3].activeIcon,
        label: _items[3].label,
        iconBuilder: _items[3].iconBuilder,
        badge: name.isEmpty ? null : name.characters.first.toUpperCase(),
      ),
    ];
    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: AppBottomNav(
        currentIndex: navigationShell.currentIndex,
        items: items,
        onTap: (index) => navigationShell.goBranch(
          index,
          // Tapping the already-active tab pops it back to that branch's
          // own root instead of leaving it on a pushed sub-screen — the
          // standard StatefulShellRoute pattern.
          initialLocation: index == navigationShell.currentIndex,
        ),
      ),
    );
  }
}

Widget _bars(Color color) => NavBarsIcon(color: color);
