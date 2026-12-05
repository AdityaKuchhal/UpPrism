/// Tells a sign-out the app asked for (the Sign out button, saving a new
/// password, backing out of a reset) apart from one Supabase did on its
/// own (refresh token revoked or expired, a 401 that survived a refresh).
/// Only the second kind shows "Your session expired" (A-07) on sign-in.
///
/// Call [expect] right before any deliberate `auth.signOut()`. The
/// signedOut event that follows consumes it.
class SignOutIntent {
  SignOutIntent._();

  static bool _expected = false;

  static void expect() => _expected = true;

  /// Whether the sign-out that just happened was asked for. Resets.
  static bool consume() {
    final expected = _expected;
    _expected = false;
    return expected;
  }

  /// A session that couldn't be restored at launch (see
  /// AuthService.refreshSessionIfNeeded): picked up by authProvider when
  /// it starts, since nothing is listening yet when it happens.
  static bool restoreFailed = false;
}
