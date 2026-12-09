// Verifies: (1) Sprout is the default for everyone and gender never picks
// the theme (Frontend Spec v3 §3.6, FT-068), (2) an optional look persists
// PER CHILD, not as a single global override, (3) legacy 'boy'/'girl'
// prefs values migrate to Ocean/Blossom, and (4) AppThemeMode.system
// switches immediately on simulated platform brightness change.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/core/theme/app_colors.dart';
import 'package:upprism/core/theme/theme_provider.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';

ChildModel _child(String id, String gender) => ChildModel(
      id: id,
      parentId: 'parent-1',
      name: 'Test Child $id',
      dateOfBirth: DateTime(2021, 1, 1),
      gender: gender,
      ageGroup: '3-4',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Sprout is the default before and after a child exists, for any gender', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await Future<void>.delayed(Duration.zero);

    expect(container.read(activeColorSchemeProvider), same(AppColors.sproutLight));

    container.read(childNotifierProvider.notifier).setChild(_child('child-g', 'Girl'));
    expect(container.read(activeColorSchemeProvider), same(AppColors.sproutLight));

    container.read(childNotifierProvider.notifier).setChild(_child('child-b', 'Boy'));
    expect(container.read(activeColorSchemeProvider), same(AppColors.sproutLight));
  });

  test('an optional look is remembered per child, not globally', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await Future<void>.delayed(Duration.zero);

    final childA = _child('child-a', 'Boy');
    final childB = _child('child-b', 'Boy');

    container.read(childNotifierProvider.notifier).setChild(childA);
    await container
        .read(themeNotifierProvider.notifier)
        .setFamilyOverride('child-a', ThemeFamily.blossom);
    expect(container.read(activeColorSchemeProvider), same(AppColors.blossomLight));

    // Child B has no look chosen: Sprout, independent of child A.
    container.read(childNotifierProvider.notifier).setChild(childB);
    expect(container.read(activeColorSchemeProvider), same(AppColors.sproutLight));

    // Back to child A: still remembered.
    container.read(childNotifierProvider.notifier).setChild(childA);
    expect(container.read(activeColorSchemeProvider), same(AppColors.blossomLight));

    // Clearing it returns child A to Sprout.
    await container.read(themeNotifierProvider.notifier).setFamilyOverride('child-a', null);
    expect(container.read(activeColorSchemeProvider), same(AppColors.sproutLight));
  });

  test("legacy 'boy'/'girl' overrides load as Ocean/Blossom", () async {
    SharedPreferences.setMockInitialValues({
      'theme_palette_overrides_by_child': '{"child-o":"boy","child-p":"girl","child-x":"???"}',
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    // Create the notifier, then let its async prefs load settle.
    container.read(themeNotifierProvider);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final overrides = container.read(themeNotifierProvider).familyOverrides;
    expect(overrides['child-o'], ThemeFamily.ocean);
    expect(overrides['child-p'], ThemeFamily.blossom);
    expect(overrides.containsKey('child-x'), isFalse);
  });

  testWidgets('AppThemeMode.system switches immediately on platform brightness change',
      (tester) async {
    late ProviderContainer container;

    await tester.pumpWidget(
      ProviderScope(
        child: Builder(builder: (context) {
          container = ProviderScope.containerOf(context);
          return const SizedBox();
        }),
      ),
    );
    await tester.pump();

    // Default is AppThemeMode.system.
    expect(container.read(themeNotifierProvider).themeMode, AppThemeMode.system);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    tester.binding.handlePlatformBrightnessChanged();
    await tester.pump();
    expect(container.read(activeColorSchemeProvider).isDark, isFalse);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.binding.handlePlatformBrightnessChanged();
    await tester.pump();
    expect(container.read(activeColorSchemeProvider).isDark, isTrue);

    addTearDown(() => tester.platformDispatcher.clearPlatformBrightnessTestValue());
  });

  test('explicit light/dark mode overrides system brightness', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await Future<void>.delayed(Duration.zero);

    await container.read(themeNotifierProvider.notifier).setThemeMode(AppThemeMode.dark);
    expect(container.read(activeColorSchemeProvider).isDark, isTrue);

    await container.read(themeNotifierProvider.notifier).setThemeMode(AppThemeMode.light);
    expect(container.read(activeColorSchemeProvider).isDark, isFalse);
  });

  test('the saved mode is applied on the first frame when prefs are preloaded',
      () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [startupPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    // No await between creating the provider and reading it.
    expect(container.read(themeNotifierProvider).themeMode, AppThemeMode.dark);
    expect(container.read(activeColorSchemeProvider).isDark, isTrue);
  });

  test('the choice survives a restart', () async {
    final first = ProviderContainer();
    await Future<void>.delayed(Duration.zero);
    await first.read(themeNotifierProvider.notifier).setThemeMode(AppThemeMode.light);
    first.dispose();

    final prefs = await SharedPreferences.getInstance();
    final second = ProviderContainer(
      overrides: [startupPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(second.dispose);
    expect(second.read(themeNotifierProvider).themeMode, AppThemeMode.light);
  });
}
