// FT-069: every theme, light and dark, meets the WCAG AA targets in
// Frontend Spec v3 §3.3: 4.5:1 for body text, 3:1 for icons, outlines and
// large text.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/core/theme/app_colors.dart';

double _ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

const _schemes = {
  'Sprout Light': AppColors.sproutLight,
  'Sprout Dark': AppColors.sproutDark,
  'Ocean Light': AppColors.oceanLight,
  'Ocean Dark': AppColors.oceanDark,
  'Blossom Light': AppColors.blossomLight,
  'Blossom Dark': AppColors.blossomDark,
};

void main() {
  for (final MapEntry(key: name, value: s) in _schemes.entries) {
    group(name, () {
      void atLeast(String pair, Color fg, Color bg, double target) {
        expect(
          _ratio(fg, bg),
          greaterThanOrEqualTo(target),
          reason: '$name $pair',
        );
      }

      test('text', () {
        for (final bg in {
          'background': s.background,
          'surface': s.surface,
          'surface-soft': s.surfaceSoft,
          'surface-raised': s.surfaceRaised,
        }.entries) {
          atLeast('text-primary on ${bg.key}', s.textPrimary, bg.value, 4.5);
          atLeast('text-secondary on ${bg.key}', s.textSecondary, bg.value, 4.5);
        }
        atLeast('text-primary on primary-tint', s.textPrimary, s.primaryTint, 4.5);
        atLeast('primary as text on background', s.primary, s.background, 4.5);
        atLeast('primary-strong on primary-tint', s.primaryStrong, s.primaryTint, 4.5);
      });

      test('filled buttons', () {
        atLeast('on-primary on primary', s.onPrimary, s.primary, 4.5);
        atLeast('on-primary on primary-strong (pressed)', s.onPrimary,
            s.primaryStrong, 4.5);
      });

      test('icons, outlines and focus', () {
        atLeast('secondary icon on surface', s.secondary, s.surface, 3);
        atLeast('border-strong on surface', s.borderStrong, s.surface, 3);
        atLeast('focus ring on background', AppColors.focusRing, s.background, 3);
      });

      test('status and domain colours', () {
        for (final status in [
          AppColors.success,
          AppColors.warning,
          AppColors.error,
          AppColors.info,
        ]) {
          final c = AppColors.statusFor(status, isDark: s.isDark);
          atLeast('status $c on surface', c, s.surface, 4.5);
          // Filled status buttons keep white text in every theme.
          atLeast('white on $status', Colors.white, status, 4.5);
        }
        for (final d in AppColors.domainColors.keys) {
          final c = AppColors.domainColorFor(d, isDark: s.isDark)!;
          atLeast('$d accent on surface', c, s.surface, 3);
        }
      });
    });
  }
}
