import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/api/api_client.dart';
import '../../../core/services/supabase_service.dart';
import '../domain/auth_failure.dart';

/// What happened after Create account.
enum SignUpOutcome {
  /// A code was emailed; the parent must enter it before continuing.
  needsVerification,

  /// Email confirmation is off for this environment: already signed in.
  signedIn,
}

/// The email/password auth calls the sign-up, sign-in and verify screens
/// make. Screens depend on this rather than on Supabase directly so they
/// can be widget-tested with a fake (see test/features/auth/).
///
/// Every method throws [AuthFailure] (never a raw provider error) on
/// failure.
abstract class AuthGateway {
  Future<SignUpOutcome> signUp({
    required String name,
    required String email,
    required String password,
  });

  /// Checks the 6-digit code from the sign-up email. On success the parent
  /// is signed in.
  Future<void> verifySignupCode({required String email, required String code});

  /// Emails a fresh sign-up code.
  Future<void> resendSignupCode({required String email});

  Future<void> signIn({required String email, required String password});

  String? get currentUserId;
}

final authGatewayProvider = Provider<AuthGateway>((_) => SupabaseAuthGateway());

class SupabaseAuthGateway implements AuthGateway {
  GoTrueClient get _auth => SupabaseService.auth;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on AuthFailure {
      rethrow;
    } on AuthException catch (e) {
      throw AuthFailure.fromAuthException(e);
    } catch (_) {
      throw AuthFailure.network;
    }
  }

  Future<void> _storeToken(Session? session) async {
    if (session != null) await ApiClient.setToken(session.accessToken);
  }

  @override
  Future<SignUpOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) {
    return _guard(() async {
      final res = await _auth.signUp(
        email: email.trim(),
        password: password,
        // The profiles row is created by the handle_new_user trigger from
        // this metadata (supabase/migrations/20260925000000_*).
        data: {'full_name': name.trim()},
      );

      // With confirmations on, Supabase doesn't error for an address that
      // is already registered and confirmed: it returns a placeholder user
      // with no identities and sends no email (so the address can't be
      // probed). Treat that as A-04 rather than sending the parent to a
      // code that will never arrive.
      final user = res.user;
      if (user != null && (user.identities?.isEmpty ?? false)) {
        throw AuthFailure.accountMayExist;
      }

      if (res.session != null) {
        await _storeToken(res.session);
        return SignUpOutcome.signedIn;
      }
      return SignUpOutcome.needsVerification;
    });
  }

  @override
  Future<void> verifySignupCode({required String email, required String code}) {
    return _guard(() async {
      final res = await _auth.verifyOTP(
        email: email.trim(),
        token: code,
        type: OtpType.signup,
      );
      await _storeToken(res.session);
    });
  }

  @override
  Future<void> resendSignupCode({required String email}) {
    return _guard(() async {
      await _auth.resend(type: OtpType.signup, email: email.trim());
    });
  }

  @override
  Future<void> signIn({required String email, required String password}) {
    return _guard(() async {
      final res = await _auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      await _storeToken(res.session);
    });
  }

  @override
  String? get currentUserId {
    try {
      return SupabaseService.currentUser?.id;
    } catch (_) {
      return null;
    }
  }
}
