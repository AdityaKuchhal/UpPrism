import 'dart:ui' show ImageFilter;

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

  /// Draws the icon in [Color] in place of [icon], for glyphs no icon font
  /// has (e.g. the deck's thin Progress bars).
  final Widget Function(Color color)? iconBuilder;

  const AppBottomNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badge,
    this.iconBuilder,
  });
}

/// Three thin rounded bars (short, tall, medium): the deck's Progress icon.
class NavBarsIcon extends StatelessWidget {
  final Color color;
  const NavBarsIcon({super.key, required this.color});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(22), painter: _BarsPainter(color));
}

class _BarsPainter extends CustomPainter {
  final Color color;
  _BarsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final bottom = size.height * 0.85;
    for (final (x, top) in [(0.25, 0.5), (0.5, 0.15), (0.75, 0.35)]) {
      canvas.drawLine(
        Offset(size.width * x, bottom),
        Offset(size.width * x, size.height * top),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.color != color;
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
            borderRadius: _barRadius,
            boxShadow: AppShadows.elevation1(scheme.isDark),
          ),
          // Frosted glass over the content scrolling underneath (deck).
          child: ClipRRect(
            borderRadius: _barRadius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.82),
                  borderRadius: _barRadius,
                  border: Border.all(color: scheme.border),
                ),
                // 66pt at the default text size; grows instead of clipping when
                // large accessibility text makes the items taller.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 66),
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
          ),
        ),
      ),
    );
  }
}

const _barRadius = BorderRadius.all(Radius.circular(32));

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
            constraints: const BoxConstraints(minWidth: 48, minHeight: 66),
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
                        // Rounded rectangle, not a stadium (deck).
                        borderRadius: AppRadius.xlRadius,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.space5,
                          vertical: AppSpacing.space2,
                        ),
                        child: _NavItemContent(
                          item: item,
                          selected: true,
                          color: color,
                          scheme: scheme,
                        ),
                      )
                    : _NavItemContent(
                        item: item,
                        selected: false,
                        color: color,
                        scheme: scheme,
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
  final AppColorScheme scheme;

  const _NavItemContent({
    required this.item,
    required this.selected,
    required this.color,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (item.badge != null)
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            // Mint circle with a teal initial (deck), on or off.
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? scheme.onPrimary : scheme.primaryTint,
            ),
            child: Text(
              item.badge!,
              textScaler: TextScaler.noScaling,
              style: AppTypography.typeCaption.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else if (item.iconBuilder != null)
          item.iconBuilder!(color)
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
