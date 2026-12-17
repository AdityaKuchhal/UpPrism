/// Sign-up / sign-in field checks with plain-language messages (FT-011).
///
/// Each returns null when the value is fine. Password rules follow the
/// Security & Access doc: a minimum length only, no forced symbol / number /
/// uppercase rules, and password managers must work.
class AuthValidators {
  AuthValidators._();

  static const minPasswordLength = 8;

  // Deliberately loose: something@something.tld, no spaces. The real check
  // is the verification code. Don't cap the TLD length (.studio, .family).
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? name(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter your name.';
    return null;
  }

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter your email.';
    if (!_email.hasMatch(v)) {
      return 'That doesn’t look like an email. Check for typos.';
    }
    return null;
  }

  /// For creating a password.
  static String? newPassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Choose a password.';
    if (v.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters.';
    }
    return null;
  }

  static String? confirmPassword(String? value, String password) {
    final v = value ?? '';
    if (v.isEmpty) return 'Type your password again.';
    if (v != password) return 'Passwords don’t match.';
    return null;
  }

  /// For signing in: only presence. Length rules apply when creating a
  /// password, not when entering an existing one.
  static String? existingPassword(String? value) {
    if ((value ?? '').isEmpty) return 'Enter your password.';
    return null;
  }
}
