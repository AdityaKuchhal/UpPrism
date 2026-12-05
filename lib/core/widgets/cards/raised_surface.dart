import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/theme_provider.dart';

/// The raised teal finish (Frontend Spec v3 §3.2): primary-to-primary-strong
/// gradient, a soft top highlight and a lower inner shadow. Used for
/// primary buttons, selected answer rows, selected chips and tabs, the
/// active tab-bar pill, done activity cards and the focus-area rows.
///
/// Content placed inside should use `scheme.onPrimary`. Everything that is
/// not selected, done or primary stays flat — don't use this for emphasis
/// elsewhere.
class RaisedSurface extends ConsumerWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  /// Light themes add a soft glow under the surface. Turn it off where the
  /// surface sits inside another raised element or a tight row.
  final bool glow;

  const RaisedSurface({
    super.key,
    required this.child,
    this.borderRadius = AppRadius.pillRadius,
    this.padding,
    this.glow = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    // Two stacked decorations so the sheen sits between the fill and the
    // content — painting it in front would tint the label too.
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppShadows.raisedGradient(scheme),
        borderRadius: borderRadius,
        boxShadow: glow ? AppShadows.raisedGlow(scheme) : const [],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppShadows.raisedSheen(scheme),
          borderRadius: borderRadius,
        ),
        child: padding == null ? child : Padding(padding: padding!, child: child),
      ),
    );
  }
}
