import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/activities/presentation/pages/activities_page.dart';
import '../../features/activities/presentation/pages/activity_completion_page.dart';
import '../../features/activities/presentation/pages/activity_page.dart';
import '../../features/activities/presentation/pages/activity_session_page.dart';
import '../../features/assessment/presentation/pages/results_page.dart';
import '../../features/assessment/presentation/pages/questionnaire_page.dart';
import '../../features/auth/presentation/pages/auth_page.dart';
import '../../features/auth/presentation/pages/email_verification_page.dart';
import '../../features/auth/presentation/pages/forgot_password_page.dart';
import '../../features/auth/presentation/pages/reset_password_page.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/presentation/providers/password_recovery_provider.dart';
import '../../features/auth/presentation/providers/user_scope.dart';
import '../../features/dashboard/presentation/pages/dashboard_page.dart';
import '../../features/onboarding/presentation/pages/child_profile_page.dart';
import '../../features/onboarding/presentation/pages/consent_page.dart';
import '../../features/onboarding/presentation/pages/intro_page.dart';
import '../../features/profile/data/analytics_consent.dart';
import '../../features/profile/presentation/pages/privacy_page.dart';
import '../../features/profile/presentation/pages/profile_page.dart';
import '../../features/progress/presentation/pages/progress_page.dart';
import '../../features/splash/presentation/pages/splash_page.dart';
import '../widgets/feedback/not_found_screen.dart';
import 'app_routes.dart';
import 'app_shell.dart';
import 'route_guards.dart';

// ── Router ────────────────────────────────────────────────────────────────────
//
// Route table + a thin `redirect:` that delegates to route_guards.dart. All
// auth/onboarding-step/back-navigation logic lives there — this file should
// stay a plain map of path -> screen. See route_guards.dart's doc comments
// for the guard design.

final appRouterProvider = Provider<GoRouter>((ref) {
  // Registered before _AuthRefreshNotifier so the cache is already cleared
  // when the router re-runs its redirect after a sign-out.
  ref.listen(authProvider, (previous, next) {
    clearOnboardingCacheOnSignOut(ref, next);
    clearUserScopeOnUserChange(ref, previous, next);
    if (previous?.user?.id != next.user?.id) {
      unawaited(syncAnalyticsConsent(ref, next.user?.id));
    }
  });

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: _AuthRefreshNotifier(ref),
    redirect: (context, state) => evaluateRedirect(ref, state.matchedLocation),
    routes: [
      // ── Signed-out group ──────────────────────────────────────────────────
      GoRoute(
        path: AppRoutes.splash,
        name: 'splash',
        builder: (context, state) => const SplashPage(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        name: 'welcome',
        builder: (context, state) => const IntroPage(),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        name: 'sign-up',
        builder: (context, state) {
          final email = state.uri.queryParameters['email'];
          return AuthPage(email: email, initialIsSignUp: true);
        },
      ),
      GoRoute(
        path: AppRoutes.signIn,
        name: 'sign-in',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          return AuthPage(
            email: params['email'],
            initialIsSignUp: false,
            passwordWasReset: params['reset'] == 'done',
            sessionExpired: params['session'] == 'expired',
          );
        },
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        name: 'verify-email',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          return EmailVerificationPage(
            email: params['email'] ?? '',
            sendOnOpen: params['resend'] == '1',
          );
        },
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        name: 'forgot-password',
        builder: (context, state) =>
            ForgotPasswordPage(email: state.uri.queryParameters['email']),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        name: 'reset-password',
        // Reached only through PasswordRecoveryNotifier, which handles the
        // emailed link itself: the reset code never appears in a route.
        builder: (context, state) => const ResetPasswordPage(),
      ),

      // ── Onboarding group ──────────────────────────────────────────────────
      GoRoute(
        path: AppRoutes.onboardingConsent,
        name: 'onboarding-consent',
        builder: (context, state) => const ConsentPage(),
      ),
      GoRoute(
        path: AppRoutes.onboardingChildProfile,
        name: 'onboarding-child-profile',
        builder: (context, state) => const ChildProfilePage(),
      ),
      GoRoute(
        path: AppRoutes.onboardingAssessment,
        name: 'onboarding-assessment',
        builder: (context, state) => const QuestionnairePage(),
      ),
      GoRoute(
        path: AppRoutes.onboardingPriorities,
        name: 'onboarding-priorities',
        builder: (context, state) => const ResultsPage(),
      ),

      // ── Authenticated + onboarded: detail routes (no bottom nav) ─────────
      // Pushed on top of the shell rather than nested inside it, so the
      // bottom nav chrome simply isn't part of this screen's tree — the
      // simpler of the two options GoRouter supports here (see FT-003
      // report for the tradeoff).
      GoRoute(
        path: AppRoutes.privacy,
        name: 'privacy',
        builder: (context, state) => const PrivacyPage(),
      ),
      GoRoute(
        path: AppRoutes.checkIn,
        name: 'check-in',
        builder: (context, state) => const QuestionnairePage(repeat: true),
      ),
      GoRoute(
        path: AppRoutes.checkInResults,
        name: 'check-in-results',
        builder: (context, state) => const ResultsPage(repeat: true),
      ),
      GoRoute(
        path: AppRoutes.editChild,
        name: 'edit-child',
        builder: (context, state) => const ChildProfilePage(editing: true),
      ),
      GoRoute(
        path: AppRoutes.activityPattern,
        name: 'activity',
        builder: (context, state) {
          final activityId = state.pathParameters['activityId']!;
          return ActivityPage(
            activityId: activityId,
            todaysPick: state.uri.queryParameters['from'] == 'pick',
            recommendationId: state.uri.queryParameters['rec'],
          );
        },
      ),
      GoRoute(
        path: AppRoutes.activitySessionPattern,
        name: 'activity-session',
        builder: (context, state) => ActivitySessionPage(
          activityId: state.pathParameters['activityId']!,
          sessionId: state.pathParameters['sessionId']!,
          startedAt:
              DateTime.tryParse(state.uri.queryParameters['started'] ?? '') ??
                  DateTime.now(),
        ),
      ),
      GoRoute(
        path: AppRoutes.activityCompletionPattern,
        name: 'activity-completion',
        builder: (context, state) {
          final activityId = state.pathParameters['activityId']!;
          final secs = int.tryParse(state.uri.queryParameters['secs'] ?? '');
          return ActivityCompletionPage(
            activityId: activityId,
            sessionId: state.uri.queryParameters['session'],
            duration: secs == null ? null : Duration(seconds: secs),
          );
        },
      ),

      // ── Authenticated + onboarded: bottom-nav shell ───────────────────────
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.home,
              name: 'home',
              builder: (context, state) => const DashboardPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.activities,
              name: 'activities',
              builder: (context, state) => const ActivitiesPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.progress,
              name: 'progress',
              builder: (context, state) => const ProgressPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.profile,
              name: 'profile',
              builder: (context, state) => const ProfilePage(),
            ),
          ]),
        ],
      ),
    ],
    // Unknown AND deprecated routes both land here: nothing in this table
    // references an old path anymore, so any leftover bookmark/hardcoded
    // link to e.g. /dashboard or /parent-signup naturally falls through to
    // this, same as a genuinely unknown path — never a crash.
    errorBuilder: (context, state) => const NotFoundScreen(),
  );
});

// Bridges Riverpod auth state changes into GoRouter's Listenable refresh system
class _AuthRefreshNotifier extends ChangeNotifier {
  _AuthRefreshNotifier(Ref ref) {
    ref.listen(authProvider, (_, __) => notifyListeners());
    ref.listen(passwordRecoveryProvider, (_, __) => notifyListeners());
  }
}
