import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/onboarding/domain/models/child_model.dart';
import '../../features/onboarding/presentation/providers/onboarding_provider.dart';
import 'supabase_service.dart';

/// Loads the signed-in user's child into [childNotifierProvider], if one
/// exists — used right after sign-in/sign-up/verification so the app-wide
/// active-child state (which lib/core/theme/theme_provider.dart's
/// activeColorSchemeProvider already resolves the Ocean/Blossom theme from)
/// is populated for returning users, not just newly-onboarded ones.
///
/// This used to also decide *where* to navigate (`getPostLoginRoute`) —
/// that responsibility now belongs entirely to
/// lib/core/router/route_guards.dart's onboarding-step resolver, which
/// re-evaluates on every navigation rather than computing a one-shot
/// decision here. Callers should just `context.go(AppRoutes.home)` after
/// calling this and let the router redirect to the correct onboarding step
/// if one isn't finished — see auth_page.dart / email_verification_page.dart.
class NavigationService {
  static Future<void> loadActiveChildIfAny(WidgetRef ref) async {
    try {
      final userId = SupabaseService.currentUser?.id;
      if (userId == null) return;

      // The parent's first active child (FT-018 schema): ownership lives
      // in child_caregivers, the profile in children.
      final link = await SupabaseService.client
          .from('child_caregivers')
          .select('user_id, relationship_type, children(*)')
          .eq('user_id', userId)
          .eq('is_active', true)
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle();

      final child = link?['children'] as Map<String, dynamic>?;
      if (link == null || child == null) return;
      applyChildRow(ref, {
        ...child,
        'user_id': link['user_id'],
        'relationship_type': link['relationship_type'],
      });
    } catch (e) {
      debugPrint('Loading the active child failed: $e');
      // Best-effort: theme/state population, not a security or navigation
      // decision — route_guards.dart's own direct queries are what actually
      // gate access, so a failure here just means the theme falls back to
      // its pre-child default rather than blocking anything.
    }
  }

  /// Parses a `children` row (plus the caregiver's user_id and
  /// relationship_type) and applies it to
  /// [childNotifierProvider] — split out from [loadActiveChildIfAny] so
  /// this parsing/wiring step (the actual fix: this was never called at all
  /// for a returning sign-in before FT-003, only during fresh onboarding —
  /// see git history) is unit-testable without a live Supabase connection.
  /// See test/core/services/navigation_service_test.dart.
  static void applyChildRow(WidgetRef ref, Map<String, dynamic> response) {
    final child = ChildModel(
      id: response['id'] as String,
      parentId: response['user_id'] as String,
      name: response['preferred_name'] as String,
      dateOfBirth: DateTime.parse(response['date_of_birth'] as String),
      gender: response['gender'] as String? ?? '',
      ageGroup: '',
      relationship: response['relationship_type'] as String?,
      createdAt: DateTime.parse(response['created_at'] as String),
      updatedAt: DateTime.parse(response['updated_at'] as String),
    );

    ref.read(childNotifierProvider.notifier).setChild(child);
  }
}
