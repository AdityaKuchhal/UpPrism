import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/theme_provider.dart';

/// The round back button at the top left of auth and onboarding screens:
/// a 40pt circle with a 1px border, inside a 44pt tap area (Apple's
/// minimum). Disabled when [onPressed] is null.
class AppBackButton extends ConsumerWidget {
  final VoidCallback? onPressed;

  const AppBackButton({super.key, required this.onPressed});

  static const double _tapSize = 44;
  static const double _circleSize = 40;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final disabled = onPressed == null;
    return Semantics(
      button: true,
      enabled: !disabled,
      label: 'Back',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: _tapSize,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Center(
              child: Container(
                width: _circleSize,
                height: _circleSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.surface,
                  border: Border.all(color: scheme.border),
                ),
                child: Icon(
                  Icons.arrow_back_rounded,
                  size: 20,
                  color: disabled ? scheme.disabledText : scheme.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
