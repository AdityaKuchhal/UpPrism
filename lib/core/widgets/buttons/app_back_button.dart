import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/theme_provider.dart';
import '../../theme/app_icons.dart';

/// The round back button at the top left of auth and onboarding screens:
/// a 40pt circle with a 1px border, inside a 44pt tap area (Apple's
/// minimum). Disabled when [onPressed] is null.
class AppBackButton extends ConsumerWidget {
  final VoidCallback? onPressed;

  /// The questionnaire's Close uses the same circle with an X.
  final IconData icon;
  final String semanticLabel;

  /// The circle's size. The questionnaire's bottom bar matches the 56pt
  /// Next button; the tap area never drops below 44pt.
  final double size;

  const AppBackButton({
    super.key,
    required this.onPressed,
    this.icon = AppIcons.arrowLeft,
    this.semanticLabel = 'Back',
    this.size = 40,
  });

  static const double _minTap = 44;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final disabled = onPressed == null;
    return Semantics(
      button: true,
      enabled: !disabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size < _minTap ? _minTap : size,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.surface,
                  border: Border.all(color: scheme.hairline),
                ),
                child: Icon(
                  icon,
                  size: size > 48 ? 24 : 20,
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
