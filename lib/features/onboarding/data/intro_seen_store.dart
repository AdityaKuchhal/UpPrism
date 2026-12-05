import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/router/app_routes.dart';

/// Device-local "the 3-slide intro has been seen" flag. A non-sensitive
/// onboarding preference, so SharedPreferences is the right store (TRD v2
/// local storage table). It is not account data: a fresh install shows
/// the intro again.
class IntroSeenStore {
  IntroSeenStore._();

  static const key = 'onboarding_intro_seen';

  static Future<bool> isSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key) ?? false;
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, true);
  }

  /// Forget the flag so the intro shows again. Used by the debug-only
  /// `DebugIntroResetButton`; not reachable in release builds.
  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}

/// Where the splash sends someone (FT-010):
/// - signed in: Home (route guards then resume any unfinished onboarding
///   step);
/// - signed out, first launch: the 3-slide intro;
/// - signed out, intro already seen: straight to Sign in.
String splashDestination({
  required bool isAuthenticated,
  required bool introSeen,
}) {
  if (isAuthenticated) return AppRoutes.home;
  return introSeen ? AppRoutes.signIn : AppRoutes.welcome;
}
