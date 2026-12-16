import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/theme_provider.dart';
import '../cards/raised_surface.dart';
import '../spring_pill.dart';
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
      CustomPaint(size: const Size.square(22), painter: _BarsPainter(color));
}

class _BarsPainter extends CustomPainter {
  final Color color;
  _BarsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.75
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

    // Floating glass bar over the content (the shell sets extendBody):
    // 16 from the sides, [bottomGap] from the bottom edge, 6 padding round
    // four equal slots. Pages pad their scroll content by [contentPadding].
    // A fade behind the bar so content scrolling past it, and through the
    // gap below it, softens into the background instead of cutting off.
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.6, 1],
                  colors: [
                    scheme.background.withValues(alpha: 0),
                    scheme.background.withValues(alpha: 0.85),
                    scheme.background,
                  ],
                ),
              ),
            ),
          ),
        ),
        _bar(context, scheme),
      ],
    );
  }

  /// Space under the bar: 24 above the frame bottom with a home
  /// indicator, so the bar sits just inside the safe area. 14 where there
  /// is no inset.
  static double bottomGap(BuildContext context) {
    // The device's own inset, read from the view: inside the shell's body
    // (extendBody) MediaQuery's bottom padding already holds the bar's
    // height, which counted the bar twice and left empty space at the end
    // of every tab.
    final inset = MediaQueryData.fromView(View.of(context)).padding.bottom;
    return inset == 0 ? 14 : math.max(14, inset - 10);
  }

  /// Bottom padding for scroll content to clear the bar by 16.
  static double contentPadding(BuildContext context) =>
      bottomGap(context) + _barHeight + 16;

  Widget _bar(BuildContext context, AppColorScheme scheme) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomGap(context)),
      child: SoftGlass(
        borderRadius: _barRadius,
        opacity: 0.88,
        blur: 16,
        borderColor: scheme.cardBorder.withValues(alpha: 0.9),
        shadows: AppShadows.elevFloat,
        // 5 inside the 1px border: a 62pt capsule round 50pt slots.
        padding: const EdgeInsets.all(_inset),
        // One pill under the row that springs to the selected slot.
        child: Stack(
          children: [
            Positioned.fill(
              child: SpringPill(
                index: currentIndex,
                count: items.length,
                child: RaisedSurface(
                  key: AppBottomNav.pillKey,
                  borderRadius: _pillRadius,
                  shadows: AppShadows.raisedSm(scheme),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: _NavItem(
                      item: items[i],
                      selected: i == currentIndex,
                      scheme: scheme,
                      duration: _slide(context),
                      onTap: () => onTap(i),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Capsules at any height; the pill stays concentric with the bar.
const _barRadius = AppRadius.pillRadius;
const _pillRadius = AppRadius.pillRadius;
const _inset = 6.0;
const _slotHeight = 50.0;
const _barHeight = _slotHeight + 2 * _inset;

/// Pill slide and label colour change; instant with Reduce Motion.
Duration _slide(BuildContext context) => MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 280);

class _NavItem extends StatelessWidget {
  final AppBottomNavItem item;
  final bool selected;
  final AppColorScheme scheme;
  final Duration duration;
  final VoidCallback onTap;

  const _NavItem({
    required this.item,
    required this.selected,
    required this.scheme,
    required this.duration,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? scheme.onPrimary : scheme.textSecondary;
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space1,
        vertical: 3,
      ),
      // Colour follows the pill as it slides in or out.
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: duration,
        curve: AppMotion.standardCurve,
        builder: (context, c, _) => _NavItemContent(
          item: item,
          selected: selected,
          color: c ?? color,
          scheme: scheme,
        ),
      ),
    );

    final body = ConstrainedBox(
      // 50pt slot (62pt bar) at the default size; grows with large text.
      constraints: const BoxConstraints(minHeight: _slotHeight),
      child: Center(heightFactor: 1, child: content),
    );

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

  Widget _icon() {
    if (item.badge != null) {
      return Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          // White on the selected pill (spec 10.7.8), mint otherwise.
          color: scheme.isDark
              ? scheme.primaryTint
              : (selected ? Colors.white : scheme.monogramFill),
        ),
        child: Text(
          item.badge!,
          textScaler: TextScaler.noScaling,
          style: AppTypography.typeMonogram.copyWith(
            color: scheme.isDark
                ? scheme.primary
                : (selected ? scheme.raisedBottom : scheme.primaryStrong),
          ),
        ),
      );
    }
    // 26pt slot so icons share the monogram's centre line.
    return SizedBox(
      height: 26,
      child: Center(
        child: item.iconBuilder != null
            ? item.iconBuilder!(color)
            : Icon(
                selected ? item.activeIcon : item.icon,
                color: color,
                size: 22,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Pop(active: selected, child: _icon()),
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
            style: selected
                ? AppTypography.typeMicroStrong.copyWith(
                    fontSize: 11.5,
                    color: color,
                  )
                : AppTypography.typeCaption.copyWith(
                    fontSize: 11.5,
                    color: color,
                  ),
          ),
        ),
      ],
    );
  }
}

/// The selected tab's icon pops: up to 1.1x and springs back as the pill
/// arrives. None with Reduce Motion.
class _Pop extends StatefulWidget {
  final bool active;
  final Widget child;

  const _Pop({required this.active, required this.child});

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    value: 1,
  );

  static final _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.1,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.1,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.elasticOut)),
      weight: 65,
    ),
  ]);

  @override
  void didUpdateWidget(_Pop old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && !AppMotion.isReduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale.animate(_c), child: widget.child);
}
