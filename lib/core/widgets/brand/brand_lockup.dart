import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/app_constants.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/theme_provider.dart';

/// The supplied UpPrism mark artwork. Used unchanged in every theme — never
/// recoloured (Frontend Spec v3 §3.7, brand lockup).
class UpPrismMark extends StatelessWidget {
  static const asset = 'assets/images/upprism_mark.png';

  /// Width in logical pixels; height follows the artwork's 400:342 ratio.
  final double size;

  const UpPrismMark({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: size,
      height: size * 342 / 400,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      // Decorative next to the wordmark, which carries the name.
      excludeFromSemantics: true,
    );
  }
}

/// Mark plus the "UpPrism" wordmark (Manrope, primary-strong).
///
/// [BrandLockup.inline] sits top-left on onboarding; [BrandLockup.stacked]
/// is centred with the mark above the wordmark, for the splash and auth
/// screens.
class BrandLockup extends ConsumerWidget {
  final bool stacked;
  final double markSize;
  final TextStyle wordmarkStyle;

  static const _taglineTracking = 0.18 * 12.5;

  /// Only the stacked splash lockup carries the tagline.
  final bool showTagline;

  const BrandLockup.inline({super.key})
    : stacked = false,
      markSize = 30,
      wordmarkStyle = const TextStyle(
        fontFamily: AppTypography.manrope,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        height: 28 / 22,
        letterSpacing: -0.02 * 22,
      ),
      showTagline = false;

  const BrandLockup.stacked({super.key, this.showTagline = true})
    : stacked = true,
      markSize = 112,
      wordmarkStyle = const TextStyle(
        fontFamily: AppTypography.manrope,
        fontSize: 36,
        fontWeight: FontWeight.w800,
        height: 44 / 36,
        letterSpacing: -0.02 * 36,
      );

  /// Smaller stacked lockup above the auth card (deck 2-5 / 2-7).
  const BrandLockup.compact({super.key})
    : stacked = true,
      markSize = 48,
      wordmarkStyle = const TextStyle(
        fontFamily: AppTypography.manrope,
        fontSize: 30,
        fontWeight: FontWeight.w800,
        height: 36 / 30,
        letterSpacing: -0.02 * 30,
      ),
      showTagline = false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    // The wordmark is part of the logo, so it keeps its drawn size at any
    // system text scale (the semantics label still reads the name).
    final wordmark = Text(
      AppConstants.appName,
      textScaler: TextScaler.noScaling,
      style: wordmarkStyle.copyWith(color: scheme.primaryStrong),
    );

    if (!stacked) {
      return Semantics(
        label: AppConstants.appName,
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            UpPrismMark(size: markSize),
            const SizedBox(width: AppSpacing.space2),
            wordmark,
          ],
        ),
      );
    }

    return Semantics(
      label: showTagline
          ? '${AppConstants.appName}. ${AppConstants.tagline}'
          : AppConstants.appName,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          UpPrismMark(size: markSize),
          SizedBox(
            height: markSize < 100 ? AppSpacing.space2 : AppSpacing.space6,
          ),
          wordmark,
          if (showTagline) ...[
            const SizedBox(height: AppSpacing.space2),
            // The tagline inside the splash lockup is artwork-style
            // spaced capitals (Frontend Spec v3 §4 typography rules).
            // Letter spacing also trails the last letter; nudge by half of
            // it so the tagline sits optically centred under the wordmark.
            Transform.translate(
              offset: const Offset(_taglineTracking / 2, 0),
              child: Text(
                AppConstants.tagline.toUpperCase(),
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: AppTypography.typeMicro.copyWith(
                  color: scheme.primary,
                  letterSpacing: _taglineTracking,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
