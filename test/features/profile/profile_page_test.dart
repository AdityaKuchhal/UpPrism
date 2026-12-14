import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/core/router/app_routes.dart';
import 'package:upprism/core/theme/theme_provider.dart';
import 'package:upprism/features/auth/data/auth_gateway.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:upprism/features/profile/presentation/pages/profile_page.dart';
import 'package:upprism/features/progress/data/assessment_history_repository.dart';

import '../auth/fake_auth_gateway.dart';

void main() {
  late FakeAuthGateway auth;

  Future<ProviderContainer> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.now();
    auth = FakeAuthGateway();
    final container = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(auth),
        assessmentHistoryProvider.overrideWith(
          (ref, id) async =>
              const AssessmentHistory(scored: [], unfinished: []),
        ),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(childNotifierProvider.notifier)
        .setChild(
          ChildModel(
            id: 'child-1',
            parentId: 'user-1',
            name: 'Maya',
            dateOfBirth: DateTime(now.year - 2, now.month - 8, 1),
            gender: '',
            ageGroup: '2-3',
            createdAt: now,
            updatedAt: now,
          ),
        );
    final router = GoRouter(
      initialLocation: AppRoutes.profile,
      routes: [
        GoRoute(
          path: AppRoutes.profile,
          builder: (_, _) => const ProfilePage(),
        ),
        GoRoute(
          path: AppRoutes.progress,
          builder: (_, _) => const Text('PROGRESS'),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('shows the sections, email and appearance', (tester) async {
    await pump(tester);
    expect(find.text('Your account'), findsOneWidget);
    expect(find.text('priya@example.com'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('Questionnaire history'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('Appearance switches to Dark', (tester) async {
    final container = await pump(tester);
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Dark'));
    await tester.pumpAndSettle();
    expect(container.read(themeNotifierProvider).themeMode, AppThemeMode.dark);
  });

  testWidgets('Password emails a link to the signed-in address', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Password'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send the link'));
    await tester.pumpAndSettle();
    expect(auth.lastResetEmail, 'priya@example.com');
    expect(find.textContaining('Link sent to'), findsOneWidget);
  });

  testWidgets('Questionnaire history opens Progress on Development', (
    tester,
  ) async {
    final container = await pump(tester);
    await tester.tap(find.text('Questionnaire history'));
    await tester.pumpAndSettle();
    expect(find.text('PROGRESS'), findsOneWidget);
    expect(container.read(progressOpensDevelopmentProvider), isTrue);
  });
}
