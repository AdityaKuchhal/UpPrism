import 'dart:async';

import 'package:upprism/features/auth/data/auth_gateway.dart';
import 'package:upprism/features/auth/domain/auth_failure.dart';

/// Scriptable [AuthGateway] for the auth screen tests.
class FakeAuthGateway implements AuthGateway {
  int signUpCalls = 0;
  int signInCalls = 0;
  int resendCalls = 0;
  final List<String> verifiedCodes = [];

  /// Leave a sign-up hanging (to test the in-flight guard).
  Completer<SignUpOutcome>? pendingSignUp;
  SignUpOutcome signUpOutcome = SignUpOutcome.needsVerification;
  AuthFailure? signUpFailure;
  AuthFailure? signInFailure;
  AuthFailure? resendFailure;

  /// The one code that verifies; anything else is A-03.
  String goodCode = '123456';

  @override
  Future<SignUpOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    signUpCalls++;
    if (pendingSignUp != null) return pendingSignUp!.future;
    if (signUpFailure != null) throw signUpFailure!;
    return signUpOutcome;
  }

  @override
  Future<void> verifySignupCode({
    required String email,
    required String code,
  }) async {
    verifiedCodes.add(code);
    if (code != goodCode) throw AuthFailure.wrongOrExpiredCode;
  }

  @override
  Future<void> resendSignupCode({required String email}) async {
    resendCalls++;
    if (resendFailure != null) throw resendFailure!;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls++;
    if (signInFailure != null) throw signInFailure!;
  }

  @override
  String? get currentUserId => 'user-1';
}
