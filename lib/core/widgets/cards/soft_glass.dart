import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_motion.dart';
import '../../theme/theme_provider.dart';

/// Glass surface (Frontend Spec 4.7): surface at [opacity] over a backdrop
/// blur, a 1px near-white edge and a soft ink shadow. Only where something
/// sits over a tinted canvas: the tab bar and the dashboard focus card.
/// Falls back to an opaque fill under high contrast or reduced motion.
class SoftGlass extends ConsumerWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final double opacity;
  final double blur;

  /// Light-theme edge. Defaults to white 90%.
  final Color? borderColor;

  /// Light-theme shadow. Defaults to the focus card's 0 10 24 ink 6%.
  final List<BoxShadow>? shadows;
  final EdgeInsetsGeometry? padding;

  const SoftGlass({
    super.key,
    required this.child,
    required this.borderRadius,
    this.opacity = 0.78,
    this.blur = 12,
    this.borderColor,
    this.shadows,
    this.padding,
  });

  static const _focusShadow = [
    BoxShadow(color: Color(0x0F112E30), blurRadius: 24, offset: Offset(0, 10)),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final dark = scheme.isDark;
    final solid =
        MediaQuery.highContrastOf(context) || AppMotion.isReduced(context);
    final fill = solid
        ? 0.96
        : dark
        ? (opacity + 0.04).clamp(0.82, 0.88)
        : opacity;

    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        color: scheme.surface.withValues(alpha: fill),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.08)
              : borderColor ?? Colors.white.withValues(alpha: 0.9),
        ),
      ),
      // Inner top highlight: a thin white sheen fading out.
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.08],
            colors: [
              Colors.white.withValues(alpha: dark ? 0.04 : 0.5),
              Colors.white.withValues(alpha: 0),
            ],
          ),
        ),
        child: padding == null
            ? child
            : Padding(padding: padding!, child: child),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: dark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ]
            : shadows ?? _focusShadow,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: solid
            ? surface
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: surface,
              ),
      ),
    );
  }
}
