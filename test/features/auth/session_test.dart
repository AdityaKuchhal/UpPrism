// FT-016: session expiry vs. a sign-out the parent asked for, A-07 on
// sign-in, and clearing one parent's data when another takes over.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:upprism/core/monitoring/analytics_backend.dart';
import 'package:upprism/core/monitoring/analytics_service.dart';
import 'package:upprism/core/router/app_routes.dart';
import 'package:upprism/core/router/route_guards.dart';
import 'package:upprism/features/auth/data/auth_gateway.dart';
import 'package:upprism/features/auth/data/sign_out_intent.dart';
import 'package:upprism/features/auth/domain/auth_failure.dart';
import 'package:upprism/features/auth/presentation/pages/auth_page.dart';
import 'package:upprism/features/auth/presentation/providers/auth_provider.dart';
import 'package:upprism/features/auth/presentation/providers/user_scope.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';

import 'fake_auth_gateway.dart';

User _user(String id) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: DateTime.now().toIso8601String(),
);

AuthState _signedIn(String id) => AuthState(
  AuthChangeEvent.signedIn,
  Session(accessToken: 'token', tokenType: 'bearer', user: _user(id)),
);

final _signedOut = AuthState(AuthChangeEvent.signedOut, null);

ChildModel _child(String parentId) => ChildModel(
  id: 'child-of-$parentId',
  parentId: parentId,
  name: 'Maya',
  dateOfBirth: DateTime(2023),
  gender: 'girl',
  ageGroup: '2-3',
  createdAt: DateTime(2024),
  updatedAt: DateTime(2024),
);

class _CountingBackend implements AnalyticsBackend {
  int resets = 0;
  @override
  Future<void> capture(String event, Map<String, Object?> properties) async {}
  @override
  Future<void> identify(String userId) async {}
  @override
  Future<void> reset() async => resets++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SignOutIntent.consume();
    SignOutIntent.restoreFailed = false;
  });

  group('session expiry', () {
    AuthNotifier signedInNotifier() =>
        AuthNotifier.seeded(const AppAuthState())..onAuthEvent(_signedIn('a'));

    test('a sign-out Supabase did on its own marks the session expired', () {
      final auth = signedInNotifier()..onAuthEvent(_signedOut);
      expect(auth.state.isUnauthenticated, isTrue);
      expect(auth.state.sessionExpired, isTrue);
    });

    test('a sign-out the parent asked for does not', () {
      final auth = signedInNotifier();
      SignOutIntent.expect();
      auth.onAuthEvent(_signedOut);
      expect(auth.state.isUnauthenticated, isTrue);
      expect(auth.state.sessionExpired, isFalse);
    });

    test('no session at launch is not an expiry', () {
      final auth = AuthNotifier.seeded(
        const AppAuthState(status: AuthStatus.unauthenticated),
      )..onAuthEvent(AuthState(AuthChangeEvent.initialSession, null));
      expect(auth.state.sessionExpired, isFalse);
    });

    test('signing in again clears it', () {
      final auth = signedInNotifier()
        ..onAuthEvent(_signedOut)
        ..onAuthEvent(_signedIn('a'));
      expect(auth.state.sessionExpired, isFalse);
    });

    test('the guard sends an expired session to sign-in with A-07', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ref = container.read(Provider((ref) => ref));
      const expired = AppAuthState(
        status: AuthStatus.unauthenticated,
        sessionExpired: true,
      );
      expect(
        await evaluateRedirectFor(expired, ref, AppRoutes.home),
        AppRoutes.signInSessionExpired,
      );
      expect(
        await evaluateRedirectFor(
          const AppAuthState(status: AuthStatus.unauthenticated),
          ref,
          AppRoutes.home,
        ),
        AppRoutes.signIn,
      );
    });

    testWidgets('sign-in shows the A-07 message', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authGatewayProvider.overrideWithValue(FakeAuthGateway())],
          child: const MaterialApp(
            home: AuthPage(initialIsSignUp: false, sessionExpired: true),
          ),
        ),
      );
      await tester.pump();
      expect(find.text(AuthFailure.sessionExpired.message), findsOneWidget);
    });
  });

  group('user scope', () {
    late ProviderContainer container;
    late _CountingBackend analytics;
    late Ref ref;

    setUp(() {
      analytics = _CountingBackend();
      container = ProviderContainer(
        overrides: [
          analyticsServiceProvider.overrideWithValue(
            AnalyticsService(backend: analytics)..enable(),
          ),
        ],
      );
      ref = container.read(Provider((ref) => ref));
      container.read(childNotifierProvider.notifier).setChild(_child('a'));
    });

    tearDown(() => container.dispose());

    AppAuthState signedInAs(String id) =>
        AppAuthState(status: AuthStatus.authenticated, user: _user(id));
    const signedOut = AppAuthState(status: AuthStatus.unauthenticated);

    test('signing out clears the child and the analytics identity', () {
      clearUserScopeOnUserChange(ref, signedInAs('a'), signedOut);
      expect(container.read(childNotifierProvider), isNull);
      expect(analytics.resets, 1);
    });

    test('another account signing in never sees the last one\'s child', () {
      clearUserScopeOnUserChange(ref, signedInAs('a'), signedInAs('b'));
      expect(container.read(childNotifierProvider), isNull);
    });

    test('a token refresh for the same parent keeps everything', () {
      clearUserScopeOnUserChange(ref, signedInAs('a'), signedInAs('a'));
      expect(container.read(childNotifierProvider)?.parentId, 'a');
      expect(analytics.resets, 0);
    });

    test('signing in from signed out has nothing to clear', () {
      clearUserScopeOnUserChange(ref, signedOut, signedInAs('a'));
      expect(container.read(childNotifierProvider)?.parentId, 'a');
    });
  });
}
