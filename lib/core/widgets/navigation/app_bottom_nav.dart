import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/theme_provider.dart';
import '../cards/raised_surface.dart';
import '../cards/soft_glass.dart';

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
      CustomPaint(size: const Size.square(24), painter: _BarsPainter(color));
}

class _BarsPainter extends CustomPainter {
  final Color color;
  _BarsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final bottom = size.height * 0.85;
    for (final (x, top) in [(0.2, 0.55), (0.5, 0.18), (0.8, 0.42)]) {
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
  /// On the selected tab's pill, for tests.
  static const pillKey = ValueKey('app-bottom-nav-pill');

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

    // Floating frosted bar over the content; the shell sets extendBody so
    // pages scroll underneath. Four equal slots; the selected one is filled
    // edge to edge by the pill, with the same 8pt gap all round.
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: AppSpacing.space2),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space3),
        child: SoftGlass(
          borderRadius: _barRadius,
          opacity: 0.92,
          padding: const EdgeInsets.all(AppSpacing.space2),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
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
    );
  }
}

const _barRadius = BorderRadius.all(Radius.circular(22));
const _pillRadius = BorderRadius.all(Radius.circular(16));

// Muted teal for the selected tab in light mode: lighter and greyer than
// the primary button gradient so the bar stays calm.
const _pillTop = Color(0xFF468277);
const _pillBottom = Color(0xFF386D64);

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
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space1,
        vertical: AppSpacing.space2,
      ),
      child: _NavItemContent(
        item: item,
        selected: selected,
        color: color,
        scheme: scheme,
      ),
    );

    Widget body = ConstrainedBox(
      // 58pt slot (74pt bar) at the default size; grows with large text.
      constraints: const BoxConstraints(minHeight: 58),
      child: Center(heightFactor: 1, child: content),
    );
    if (selected) {
      body = scheme.isDark
          ? RaisedSurface(
              key: AppBottomNav.pillKey,
              glow: false,
              borderRadius: _pillRadius,
              child: body,
            )
          : DecoratedBox(
              key: AppBottomNav.pillKey,
              decoration: BoxDecoration(
                borderRadius: _pillRadius,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_pillTop, _pillBottom],
                ),
                boxShadow: [
                  BoxShadow(
                    color: _pillBottom.withValues(alpha: 0.25),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: body,
            );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: _pillRadius,
        child: InkWell(borderRadius: _pillRadius, onTap: onTap, child: body),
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
            width: 28,
            height: 28,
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
          Icon(selected ? item.activeIcon : item.icon, color: color, size: 24),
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
