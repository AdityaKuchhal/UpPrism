import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/theme_provider.dart';

/// Auth-screen canvas (Frontend Spec v3 "A. Launch and sign-up"): a soft
/// mint gradient from the top fading into the background. No animation.
class AuthBackground extends ConsumerWidget {
  final Widget child;

  const AuthBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [scheme.surfaceSoft, scheme.background],
          stops: const [0, 0.55],
        ),
      ),
      child: child,
    );
  }
}

/// The white auth card: theme surface, radius 24, soft shadow (a hairline
/// border instead in dark mode).
class AuthCard extends ConsumerWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AuthCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadius.xlRadius,
        boxShadow: AppShadows.elevation2(scheme.isDark),
        border: scheme.isDark
            ? AppShadows.darkElevationBorder(opacity: 0.14)
            : null,
      ),
      child: child,
    );
  }
}
