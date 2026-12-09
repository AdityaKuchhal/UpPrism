// Verifies the six theme token sets resolve to the exact hex values from
// Frontend Spec v3 §3.2 — a value assertion, not just "does it compile".
// See lib/core/theme/app_colors.dart (FT-068).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/core/theme/app_colors.dart';

void main() {
  test('Sprout Light matches Frontend Spec v3 §3.2 exactly', () {
    const s = AppColors.sproutLight;
    expect(s.primary, const Color(0xFF25786C));
    expect(s.primaryStrong, const Color(0xFF145C53));
    expect(s.onPrimary, const Color(0xFFFFFFFF));
    expect(s.primaryTint, const Color(0xFFE5EFED));
    expect(s.secondary, const Color(0xFF648B6C));
    expect(s.accent, const Color(0xFF99CABC));
    expect(s.background, const Color(0xFFF6FBFA));
    expect(s.surface, const Color(0xFFFFFFFF));
    expect(s.surfaceSoft, const Color(0xFFE5F4F0));
    expect(s.surfaceRaised, const Color(0xFFFFFFFF));
    expect(s.border, const Color(0xFFD6E5E2));
    expect(s.borderStrong, const Color(0xFF879895));
    expect(s.textPrimary, const Color(0xFF112E30));
    expect(s.textSecondary, const Color(0xFF536868));
    expect(s.family, ThemeFamily.sprout);
    expect(s.isDark, isFalse);
  });

  test('Sprout Dark matches Frontend Spec v3 §3.2 exactly', () {
    const s = AppColors.sproutDark;
    expect(s.primary, const Color(0xFF74C2B5));
    expect(s.primaryStrong, const Color(0xFF8ED8CB));
    expect(s.onPrimary, const Color(0xFF0B1718));
    expect(s.primaryTint, const Color(0xFF243F3D));
    expect(s.secondary, const Color(0xFF8EB795));
    expect(s.accent, const Color(0xFFA9D6C9));
    expect(s.background, const Color(0xFF0B1718));
    expect(s.surface, const Color(0xFF122223));
    expect(s.surfaceSoft, const Color(0xFF162829));
    expect(s.surfaceRaised, const Color(0xFF1B2E2F));
    expect(s.border, const Color(0xFF2C4041));
    expect(s.borderStrong, const Color(0xFF586E6F));
    expect(s.textPrimary, const Color(0xFFF1F6F5));
    expect(s.textSecondary, const Color(0xFFAABCBA));
    expect(s.isDark, isTrue);
  });

  test('Ocean and Blossom primaries and dark-theme on-primary match the spec', () {
    expect(AppColors.oceanLight.primary, const Color(0xFF356FA8));
    expect(AppColors.oceanDark.primary, const Color(0xFF73A9DB));
    expect(AppColors.oceanDark.primaryStrong, const Color(0xFF8BBFF0));
    expect(AppColors.oceanDark.onPrimary, const Color(0xFF0D1822));
    expect(AppColors.blossomLight.primary, const Color(0xFFA65981));
    expect(AppColors.blossomDark.primary, const Color(0xFFD58FB2));
    expect(AppColors.blossomDark.primaryStrong, const Color(0xFFEAA6C8));
    expect(AppColors.blossomDark.onPrimary, const Color(0xFF1B1218));
  });

  test('of() resolves family + brightness', () {
    expect(AppColors.of(ThemeFamily.sprout, isDark: false), same(AppColors.sproutLight));
    expect(AppColors.of(ThemeFamily.sprout, isDark: true), same(AppColors.sproutDark));
    expect(AppColors.of(ThemeFamily.ocean, isDark: false), same(AppColors.oceanLight));
    expect(AppColors.of(ThemeFamily.ocean, isDark: true), same(AppColors.oceanDark));
    expect(AppColors.of(ThemeFamily.blossom, isDark: false), same(AppColors.blossomLight));
    expect(AppColors.of(ThemeFamily.blossom, isDark: true), same(AppColors.blossomDark));
  });

  test('surfaceElevated keeps its pre-V2 meaning (soft in light, raised in dark)', () {
    expect(AppColors.sproutLight.surfaceElevated, AppColors.sproutLight.surfaceSoft);
    expect(AppColors.sproutDark.surfaceElevated, AppColors.sproutDark.surfaceRaised);
  });

  test('legacy static aliases mirror Sprout Light', () {
    expect(AppColors.primary, AppColors.sproutLight.primary);
    expect(AppColors.textPrimary, AppColors.sproutLight.textPrimary);
    expect(AppColors.backgroundPrimary, AppColors.sproutLight.background);
    expect(AppColors.border, AppColors.sproutLight.border);
  });

  test('semantic colors: one light set, lighter values for dark themes', () {
    expect(AppColors.success, const Color(0xFF15803D));
    expect(AppColors.warning, const Color(0xFFB45309));
    expect(AppColors.error, const Color(0xFFB91C1C));
    expect(AppColors.info, const Color(0xFF0369A1));
    expect(AppColors.statusFor(AppColors.error, isDark: false), AppColors.error);
    expect(AppColors.statusFor(AppColors.error, isDark: true), const Color(0xFFF87171));
    expect(AppColors.statusFor(AppColors.success, isDark: true), const Color(0xFF4ADE80));
  });

  test('fixed accessibility constants', () {
    expect(AppColors.focusRing, const Color(0xFF2563EB));
    expect(AppColors.scrim, const Color.fromRGBO(0, 0, 0, 0.45));
  });

  test('domain accents are the muted V2 set, light and dark', () {
    expect(AppColors.domainColors.keys, hasLength(8));
    expect(AppColors.domainColorsDark.keys, AppColors.domainColors.keys);
    expect(AppColors.domainColors['Fine Motor'], const Color(0xFFA15B7B));
    expect(AppColors.domainColors['Gross Motor'], const Color(0xFFA16336));
    expect(AppColors.domainColors['Daily Living'], const Color(0xFF538349));
    expect(AppColors.domainColors['Sensory'], const Color(0xFF268099));
    expect(AppColors.domainColors['Attention & Play'], const Color(0xFF8D619A));
    expect(AppColors.domainColors['Cognitive'], const Color(0xFF4079AC));
    expect(AppColors.domainColors['Social & Emotional'], const Color(0xFF926E24));
    expect(AppColors.domainColors['Communication'], const Color(0xFF6F6BAD));
    expect(AppColors.domainColorFor('Cognitive', isDark: true), const Color(0xFF86BAEB));
  });

  test('disabled state is fixed per brightness, not per family', () {
    expect(AppColors.sproutLight.disabledFill, isNot(AppColors.sproutDark.disabledFill));
    expect(AppColors.sproutDark.disabledFill, AppColors.oceanDark.disabledFill);
    expect(AppColors.oceanDark.disabledText, AppColors.blossomDark.disabledText);
  });
}
