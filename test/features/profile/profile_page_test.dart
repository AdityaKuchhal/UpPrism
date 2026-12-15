import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/core/router/app_routes.dart';
import 'package:upprism/core/theme/theme_provider.dart';
import 'package:upprism/features/auth/data/auth_gateway.dart';
import 'package:upprism/features/auth/domain/auth_failure.dart';
import 'package:upprism/features/profile/data/account_repository.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:upprism/features/profile/presentation/pages/profile_page.dart';
import 'package:upprism/features/progress/data/assessment_history_repository.dart';

import '../auth/fake_auth_gateway.dart';
import '../../helpers/a11y.dart';

class _FakeAccount implements AccountRepository {
  int calls = 0;
  Object? failure;

  @override
  Future<void> deleteAccount() async {
    calls++;
    if (failure != null) throw failure!;
  }
}

void main() {
  late FakeAuthGateway auth;
  late _FakeAccount account;

  Future<ProviderContainer> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.now();
    auth = FakeAuthGateway();
    account = _FakeAccount();
    final container = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(auth),
        accountRepositoryProvider.overrideWithValue(account),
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

  testWidgets('FT-059 a11y probe', (tester) async {
    mockDeviceStorage();
    await pump(tester);
    await tester.pumpAndSettle();
    await expectAccessible(tester);
  });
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

  Future<void> openDeleteAccount(WidgetTester tester) async {
    final button = find.byKey(const ValueKey('delete-account'));
    await tester.dragUntilVisible(
      button,
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Future<void> typePassword(WidgetTester tester, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('delete-account-password')),
        matching: find.byType(EditableText),
      ),
      text,
    );
    await tester.pump();
  }

  testWidgets('Delete account signs in again with the password, then deletes', (
    tester,
  ) async {
    await pump(tester);
    await openDeleteAccount(tester);
    expect(find.text('Delete your account?'), findsOneWidget);
    expect(find.textContaining("Maya's profile"), findsOneWidget);

    // Nothing without the password.
    await tester.tap(find.byKey(const ValueKey('delete-account-go')));
    await tester.pumpAndSettle();
    expect(account.calls, 0);

    await typePassword(tester, 'secret');
    await tester.tap(find.byKey(const ValueKey('delete-account-go')));
    await tester.pumpAndSettle();

    expect(auth.signInCalls, 1);
    expect(auth.lastSignInEmail, 'priya@example.com');
    expect(account.calls, 1);
    expect(auth.signOutCalls, 1);
    expect(find.text('Delete your account?'), findsNothing);
  });

  testWidgets('a wrong password or a failure deletes nothing', (tester) async {
    await pump(tester);
    await openDeleteAccount(tester);

    auth.signInFailure = AuthFailure.wrongCredentials;
    await typePassword(tester, 'nope');
    await tester.tap(find.byKey(const ValueKey('delete-account-go')));
    await tester.pumpAndSettle();
    expect(find.text("That password didn't work. Try again."), findsOneWidget);
    expect(account.calls, 0);

    auth.signInFailure = null;
    account.failure = Exception('offline');
    await tester.tap(find.byKey(const ValueKey('delete-account-go')));
    await tester.pumpAndSettle();
    expect(find.textContaining('nothing was removed'), findsOneWidget);
    expect(find.text('Delete your account?'), findsOneWidget);
  });

  testWidgets('a Google account confirms with Google, no password', (
    tester,
  ) async {
    await pump(tester);
    auth.provider = 'google';
    await openDeleteAccount(tester);
    expect(find.text("You'll confirm with Google first."), findsOneWidget);
    expect(find.byKey(const ValueKey('delete-account-password')), findsNothing);
  });
}
