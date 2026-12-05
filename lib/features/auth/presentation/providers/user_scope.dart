import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/monitoring/analytics_service.dart';
import '../../../assessment/presentation/providers/priority_selection_provider.dart';
import '../../../assessment/presentation/providers/questionnaire_provider.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../../onboarding/presentation/providers/onboarding_provider.dart';
import 'auth_provider.dart';

/// Everything that belongs to one signed-in parent. Cleared whenever that
/// parent stops being the signed-in one: the Sign out button, an expired
/// or revoked session, or another account signing in on the same phone
/// (Security & Access v2 §1.2, Frontend Spec v3 "Account switch
/// isolation"). Add new user-scoped providers here.
///
/// Nothing user-scoped is written to disk today (no drafts or caches in
/// Hive or SharedPreferences), so clearing memory, the stored API token
/// and the analytics identity covers it.
void clearUserScope(Ref ref) {
  ref.invalidate(childNotifierProvider);
  ref.invalidate(parentNotifierProvider);
  ref.invalidate(onboardingNotifierProvider);
  ref.invalidate(dashboardNotifierProvider);
  ref.invalidate(questionnaireNotifierProvider);
  ref.invalidate(questionsProvider);
  ref.invalidate(prioritySelectionNotifierProvider);
  ref.read(analyticsServiceProvider).reset();
  // Best effort: a keychain hiccup mustn't stop the sign-out.
  unawaited(ApiClient.clearToken().catchError((Object _) {}));
}

/// Called from a `ref.listen(authProvider, ...)` in appRouterProvider:
/// clears the scope when the signed-in user changes away from someone.
void clearUserScopeOnUserChange(
  Ref ref,
  AppAuthState? previous,
  AppAuthState next,
) {
  final before = previous?.user?.id;
  if (before != null && before != next.user?.id) clearUserScope(ref);
}
