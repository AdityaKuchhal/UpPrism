import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/theme_provider.dart';
import '../cards/raised_surface.dart';

class AppBottomNavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  /// Shown in a small circle in place of the icon, e.g. the child's
  /// initial on Profile (deck). Null shows [icon].
  final String? badge;

  const AppBottomNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badge,
  });
}

/// The single persistent bottom nav bar for the authenticated+onboarded
/// group (Home/Activities/Progress/Profile) — rendered once by AppShell, not
/// duplicated per screen. See lib/core/router/app_shell.dart.
class AppBottomNav extends ConsumerWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<AppBottomNavItem> items;

  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);

    // Floating rounded bar over the content (deck); the shell sets
    // extendBody so pages scroll underneath.
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: AppSpacing.space2),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl + 4),
            border: Border.all(color: scheme.border),
            boxShadow: AppShadows.elevation1(scheme.isDark),
          ),
          // 60pt at the default text size; grows instead of clipping when
          // large accessibility text makes the items taller.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < items.length; i++)
                  // Loose Flexible keeps the natural spaceEvenly layout at the
                  // default size but caps each item at an equal share of the
                  // width, so all four tabs stay on screen at large text.
                  Flexible(
                    child: _NavItem(
                      item: items[i],
                      selected: i == currentIndex,
                      scheme: scheme,
                      onTap: () => onTap(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final AppBottomNavItem item;
  final bool selected;
  final AppColorScheme scheme;
  final VoidCallback onTap;

  const _NavItem({
    required this.item,
    required this.selected,
    required this.scheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? scheme.onPrimary : scheme.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            // Full bar height at the default size, as before; taller items
            // at large text grow the bar instead.
            constraints: const BoxConstraints(minWidth: 48, minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space2,
              ),
              child: Center(
                // Size to the content, not the (now unbounded) bar height or
                // the item's full width share.
                widthFactor: 1,
                heightFactor: 1,
                // Active item: raised teal pill with icon and label; inactive
                // labels stay visible (Frontend Spec v3 §5.4).
                child: selected
                    ? RaisedSurface(
                        glow: false,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.space3,
                          vertical: AppSpacing.space1,
                        ),
                        child: _NavItemContent(
                          item: item,
                          selected: true,
                          color: color,
                        ),
                      )
                    : _NavItemContent(
                        item: item,
                        selected: false,
                        color: color,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _maxLabelScale = 1.3;

class _NavItemContent extends StatelessWidget {
  final AppBottomNavItem item;
  final bool selected;
  final Color color;

  const _NavItemContent({
    required this.item,
    required this.selected,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (item.badge != null)
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.16),
            ),
            child: Text(
              item.badge!,
              textScaler: TextScaler.noScaling,
              style: AppTypography.typeMicro.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else
          Icon(selected ? item.activeIcon : item.icon, color: color, size: 22),
        const SizedBox(height: 2),
        // Tab labels scale with system text up to 1.3x, then shrink to fit
        // their tab if still too wide — keeps all four tabs on one row.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            item.label,
            maxLines: 1,
            softWrap: false,
            textScaler: MediaQuery.textScalerOf(context)
                .clamp(maxScaleFactor: _maxLabelScale),
            style: AppTypography.typeMicro.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
