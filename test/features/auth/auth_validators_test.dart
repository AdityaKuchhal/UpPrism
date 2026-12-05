import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:upprism/features/auth/domain/auth_failure.dart';
import 'package:upprism/features/auth/domain/auth_validators.dart';

void main() {
  group('AuthValidators', () {
    test('name must not be blank', () {
      expect(AuthValidators.name('  '), isNotNull);
      expect(AuthValidators.name('Sam'), isNull);
    });

    test('email accepts normal and long-TLD addresses, rejects junk', () {
      for (final ok in [
        'a@b.co',
        'parent.name+kid@mail.example.family',
        ' x@y.studio ',
      ]) {
        expect(AuthValidators.email(ok), isNull, reason: ok);
      }
      for (final bad in ['', 'plain', 'a@b', 'a@b.c', 'a b@c.com', '@b.com']) {
        expect(AuthValidators.email(bad), isNotNull, reason: bad);
      }
    });

    test('new password needs 8+ characters and nothing else', () {
      expect(
        AuthValidators.newPassword('1234567'),
        'Use at least 8 characters.',
      );
      expect(AuthValidators.newPassword('abcdefgh'), isNull);
    });

    test('confirm password must match', () {
      expect(AuthValidators.confirmPassword('abcdefgh', 'abcdefgi'), isNotNull);
      expect(AuthValidators.confirmPassword('abcdefgh', 'abcdefgh'), isNull);
    });

    test('existing password only needs to be present', () {
      expect(AuthValidators.existingPassword(''), isNotNull);
      expect(AuthValidators.existingPassword('x'), isNull);
    });
  });

  group('AuthFailure.fromAuthException', () {
    AuthFailure map(String message, {String? code, String? status}) =>
        AuthFailure.fromAuthException(
          AuthException(message, code: code, statusCode: status),
        );

    test('maps the documented cases to A-codes', () {
      expect(
        map('Invalid login credentials', code: 'invalid_credentials').code,
        'A-01',
      );
      expect(
        map('Email not confirmed', code: 'email_not_confirmed').code,
        'A-02',
      );
      expect(
        map('Token has expired or is invalid', code: 'otp_expired').code,
        'A-03',
      );
      expect(
        map('User already registered', code: 'user_already_exists').code,
        'A-04',
      );
      expect(
        map('rate', code: 'over_email_send_rate_limit'),
        AuthFailure.tooManyEmails,
      );
      expect(map('slow down', status: '429'), AuthFailure.tooManyRequests);
      expect(AuthFailure.tooManyEmails.code, 'A-09');
      expect(AuthFailure.tooManyRequests.code, 'A-09');
    });

    test('A-03 and A-04 land on the right field', () {
      expect(map('', code: 'otp_expired').field, AuthField.code);
      expect(map('', code: 'email_exists').field, AuthField.email);
    });

    test('never passes an unknown provider message through', () {
      final f = map('some internal gotrue detail', code: 'mystery');
      expect(f, AuthFailure.unknown);
      expect(f.message, isNot(contains('gotrue')));
    });
  });
}
