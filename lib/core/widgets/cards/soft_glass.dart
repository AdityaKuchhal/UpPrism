import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_motion.dart';
import '../../theme/theme_provider.dart';

/// Frosted surface: translucent white with a top-left sheen, a white
/// highlight edge instead of a coloured border, and a wide soft shadow.
/// [opacity] lowers how much of the background shows through (1 = solid).
class SoftGlass extends ConsumerWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final double opacity;
  final EdgeInsetsGeometry? padding;

  const SoftGlass({
    super.key,
    required this.child,
    required this.borderRadius,
    this.opacity = 0.85,
    this.padding,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final dark = scheme.isDark;
    final solid =
        MediaQuery.highContrastOf(context) || AppMotion.isReduced(context);
    final top = solid ? 1.0 : opacity;
    final bottom = solid ? 1.0 : (opacity - 0.2).clamp(0.0, 1.0);

    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.surface.withValues(alpha: top),
            scheme.surface.withValues(alpha: bottom),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: dark ? 0.08 : 0.9),
        ),
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: dark
            ? const []
            : [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.08),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: solid
            ? surface
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: surface,
              ),
      ),
    );
  }
}
