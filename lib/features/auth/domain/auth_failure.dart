import 'package:supabase_flutter/supabase_flutter.dart';

/// Which form field a failure belongs to, so it can be shown inline under
/// that field instead of as a pop-up.
enum AuthField { name, email, password, confirmPassword, code, form }

/// A failure the parent can act on (Security & Access v2 §4.1).
///
/// [code] is the stable A-xx code for logs and support tickets; it is
/// never shown on screen. [message] is the plain-language text that is.
class AuthFailure implements Exception {
  final String code;
  final String message;
  final AuthField field;

  const AuthFailure(this.code, this.message, {this.field = AuthField.form});

  // ── The documented cases ────────────────────────────────────────────────
  static const wrongCredentials = AuthFailure(
    'A-01',
    'Email or password is incorrect.',
  );
  static const emailNotVerified = AuthFailure(
    'A-02',
    'Please verify your email before continuing.',
  );
  static const wrongOrExpiredCode = AuthFailure(
    'A-03',
    'That code is incorrect or has expired. Request a new one.',
    field: AuthField.code,
  );
  static const tooManyCodeAttempts = AuthFailure(
    'A-03',
    'Too many tries for now. Wait a few minutes, then request a new code.',
    field: AuthField.code,
  );
  static const accountMayExist = AuthFailure(
    'A-04',
    'An account may already exist. Try signing in or reset your password.',
    field: AuthField.email,
  );
  static const tooManyRequests = AuthFailure(
    'A-09',
    'Too many tries for now. Please wait a few minutes and try again.',
  );

  /// Sign in locked after repeated wrong passwords, or Supabase's own
  /// limiter said no. Shown with a countdown.
  static const tooManySignInAttempts = AuthFailure(
    'A-09',
    'Too many attempts. Please wait a little and try again.',
  );
  static const tooManyEmails = AuthFailure(
    'A-09',
    'We’ve sent a few emails already. Please wait a moment before asking '
        'for another.',
  );

  /// The reset link was used already, expired, was opened on a different
  /// device from the one that asked for it, or is just wrong.
  static const sessionExpired = AuthFailure(
    'A-07',
    'Your session expired. Please sign in again.',
  );
  static const resetLinkExpired = AuthFailure(
    'A-08',
    'This reset link has expired. Request a new one.',
  );
  static const samePassword = AuthFailure(
    'C-01',
    'Choose a password you haven’t used for this account before.',
    field: AuthField.password,
  );

  /// Google (or later Apple) said no, or its token didn't check out with
  /// Supabase. Cancelling is not a failure: that returns quietly (A-05).
  static const cancelled = AuthFailure('A-05', 'Sign-in was cancelled.');
  static const providerFailed = AuthFailure(
    'A-06',
    'We couldn’t sign you in right now. Please try again.',
  );
  static const network = AuthFailure(
    'G-08',
    'We couldn’t connect. Check your internet connection and try again.',
  );
  static const unknown = AuthFailure(
    'G-00',
    'Something went wrong. Please try again.',
  );

  /// The inline failure for an A-xx code the API sent (FT-071), so it
  /// shows exactly where and how the same Supabase failure would. Unknown
  /// codes give [unknown].
  static AuthFailure fromCode(String code) => switch (code) {
        'A-01' => wrongCredentials,
        'A-02' => emailNotVerified,
        'A-03' => wrongOrExpiredCode,
        'A-04' => accountMayExist,
        'A-05' => cancelled,
        'A-06' => providerFailed,
        'A-07' => sessionExpired,
        'A-08' => resetLinkExpired,
        'A-09' => tooManySignInAttempts,
        _ => unknown,
      };

  /// Maps a Supabase Auth error to the failure the parent should see.
  /// Never passes the provider's raw message through.
  static AuthFailure fromAuthException(AuthException e) {
    final code = e.code ?? '';
    final msg = e.message.toLowerCase();
    final status = e.statusCode;

    if (code == 'invalid_credentials' ||
        msg.contains('invalid login credentials')) {
      return wrongCredentials;
    }
    if (code == 'email_not_confirmed' || msg.contains('email not confirmed')) {
      return emailNotVerified;
    }
    if (code == 'otp_expired' ||
        code == 'otp_disabled' ||
        msg.contains('token has expired') ||
        msg.contains('invalid token') ||
        msg.contains('otp')) {
      return wrongOrExpiredCode;
    }
    if (code == 'user_already_exists' ||
        code == 'email_exists' ||
        msg.contains('already registered')) {
      return accountMayExist;
    }
    if (code == 'same_password' ||
        msg.contains('different from the old password')) {
      return samePassword;
    }
    if (code == 'weak_password' || msg.contains('password should be')) {
      return const AuthFailure(
        'C-01',
        'Please choose a longer password.',
        field: AuthField.password,
      );
    }
    if (code == 'email_address_invalid' || code == 'validation_failed') {
      return const AuthFailure(
        'C-01',
        'That email address doesn’t look right. Check it and try again.',
        field: AuthField.email,
      );
    }
    if (code == 'over_email_send_rate_limit' ||
        msg.contains('email rate limit') ||
        msg.contains('for security purposes, you can only request')) {
      return tooManyEmails;
    }
    if (code == 'over_request_rate_limit' || status == '429') {
      return tooManyRequests;
    }
    if (e is AuthRetryableFetchException) return network;
    return unknown;
  }
}
