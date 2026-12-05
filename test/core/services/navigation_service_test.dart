// Proves the returning-sign-in wiring works: before FT-003, a returning
// user's sign-in never populated childNotifierProvider (only fresh
// onboarding did — see git history of NavigationService.getPostLoginRoute),
// so activeColorSchemeProvider had no child to resolve a per-child look
// from on a plain sign-in. loadActiveChildIfAny/applyChildRow fixes this;
// this test chains the fix through to the resolved theme, not just "was
// setChild called".
//
// Since FT-068 the theme is Sprout for everyone and never follows gender;
// a child only changes the theme when an optional look (Ocean/Blossom) was
// chosen for them in Appearance.
//
// Uses a widget-hosted Consumer to obtain a real WidgetRef (the type
// NavigationService.applyChildRow requires) — a plain ProviderContainer
// only exposes Ref, not WidgetRef. The Supabase *fetch* half of
// loadActiveChildIfAny still isn't covered here (no live/mock Supabase
// instance in this environment). What IS covered: given a row shaped like
// what that query returns, the parsing + state wiring + theme resolution
// chain is correct end-to-end.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/core/services/navigation_service.dart';
import 'package:upprism/core/theme/app_colors.dart';
import 'package:upprism/core/theme/theme_provider.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';

Map<String, dynamic> _row({required String gender}) => {
      'id': 'child-1',
      'parent_id': 'parent-1',
      'name': 'Test Child',
      'date_of_birth': '2021-01-01T00:00:00.000Z',
      'gender': gender,
      'age_group': '3-4',
      'relationship': 'Mother',
      'created_at': '2024-01-01T00:00:00.000Z',
      'updated_at': '2024-01-01T00:00:00.000Z',
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'applyChildRow populates childNotifierProvider and the theme resolves '
    "through that child's chosen look",
    (tester) async {
      late WidgetRef capturedRef;
      late ProviderContainer container;

      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(builder: (context, ref, _) {
            capturedRef = ref;
            container = ProviderScope.containerOf(context);
            return const SizedBox();
          }),
        ),
      );
      await tester.pump();

      // No child yet: Sprout, the default.
      expect(container.read(childNotifierProvider), isNull);
      expect(container.read(activeColorSchemeProvider), same(AppColors.sproutLight));

      // This child had Blossom chosen for them earlier on this device.
      await container
          .read(themeNotifierProvider.notifier)
          .setFamilyOverride('child-1', ThemeFamily.blossom);

      // Simulate a returning sign-in fetching that child.
      NavigationService.applyChildRow(capturedRef, _row(gender: 'Boy'));
      await tester.pump();

      expect(container.read(childNotifierProvider)?.id, 'child-1');
      expect(container.read(childNotifierProvider)?.gender, 'Boy');
      // The wiring, end to end: the per-child look applies once the child
      // is populated on a plain sign-in.
      expect(container.read(activeColorSchemeProvider), same(AppColors.blossomLight));
    },
  );

  testWidgets('a child with no chosen look stays on Sprout whatever their gender',
      (tester) async {
    late WidgetRef capturedRef;
    late ProviderContainer container;

    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(builder: (context, ref, _) {
          capturedRef = ref;
          container = ProviderScope.containerOf(context);
          return const SizedBox();
        }),
      ),
    );
    await tester.pump();

    NavigationService.applyChildRow(capturedRef, _row(gender: 'Girl'));
    await tester.pump();

    expect(container.read(activeColorSchemeProvider), same(AppColors.sproutLight));
  });
}
