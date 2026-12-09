/// The stable error codes from Security & Access v2 §4 (FT-071).
///
/// The prefix names the area. Codes go into logs and support tickets and
/// are never shown on screen; [ErrorCode.message] is what the parent sees,
/// word for word from the doc. A null message means the parent sees
/// nothing for it (a duplicate tap, or AI output that is never shown).
library;

enum ErrorArea {
  auth('A'),
  child('C'),
  assessment('Q'),
  recommendation('R'),
  progress('P'),
  general('G');

  final String prefix;
  const ErrorArea(this.prefix);

  static ErrorArea? fromCode(String code) {
    for (final area in values) {
      if (code.startsWith('${area.prefix}-')) return area;
    }
    return null;
  }
}

class ErrorCode {
  final String code;
  final String? message;

  const ErrorCode(this.code, this.message);

  ErrorArea get area => ErrorArea.fromCode(code)!;

  /// Shown on screen at all.
  bool get isVisible => message != null;
}

abstract final class ErrorCatalogue {
  // ── 4.1 Authentication ────────────────────────────────────────────────
  static const a01 = ErrorCode('A-01', 'Email or password is incorrect.');
  static const a02 =
      ErrorCode('A-02', 'Please verify your email before continuing.');
  static const a03 = ErrorCode(
    'A-03',
    'That code is incorrect or has expired. Request a new one.',
  );
  static const a04 = ErrorCode(
    'A-04',
    'An account may already exist. Try signing in or reset your password.',
  );
  static const a05 = ErrorCode('A-05', 'Sign-in was cancelled.');
  static const a06 = ErrorCode(
    'A-06',
    "We couldn't sign you in right now. Please try again.",
  );
  static const a07 =
      ErrorCode('A-07', 'Your session expired. Please sign in again.');
  static const a08 =
      ErrorCode('A-08', 'This reset link has expired. Request a new one.');
  static const a09 = ErrorCode(
    'A-09',
    'Too many attempts. Please wait a little and try again.',
  );

  // ── 4.2 Child profile and forms ───────────────────────────────────────
  static const c01 = ErrorCode('C-01', 'This field is required.');
  static const c02 = ErrorCode('C-02', 'Enter a valid date of birth.');
  static const c03 = ErrorCode(
    'C-03',
    'This version currently supports children ages 1 to 5.',
  );
  static const c04 = ErrorCode(
    'C-04',
    "We couldn't save this yet. Check your connection and try again.",
  );
  static const c05 = ErrorCode('C-05', null);
  static const c06 = ErrorCode('C-06', "We couldn't save your changes.");

  // ── 4.3 Assessment ────────────────────────────────────────────────────
  static const q01 = ErrorCode('Q-01', 'Choose an answer before continuing.');
  static const q02 = ErrorCode(
    'Q-02',
    "You're offline. Your progress will continue when you reconnect.",
  );
  static const q03 = ErrorCode('Q-03', 'Progress not synced yet.');
  static const q04 = ErrorCode(
    'Q-04',
    'This check-in needs to restart because it was updated.',
  );
  static const q05 = ErrorCode(
    'Q-05',
    "We couldn't load this question. Please try again.",
  );
  static const q06 = ErrorCode('Q-06', null);
  static const q07 = ErrorCode(
    'Q-07',
    'Your answers are saved, but results are taking longer than expected.',
  );
  static const q08 = ErrorCode('Q-08', "You don't have access to this item.");

  // ── 4.4 Recommendations and AI ────────────────────────────────────────
  static const r01 = ErrorCode(
    'R-01',
    "Your plan is taking longer than expected. We'll retry.",
  );
  static const r02 = ErrorCode(
    'R-02',
    'Personalized explanation is temporarily unavailable.',
  );
  static const r03 = ErrorCode('R-03', null);
  static const r04 = ErrorCode('R-04', null);
  static const r05 =
      ErrorCode('R-05', "We're updating recommendations for this area.");
  static const r06 = ErrorCode(
    'R-06',
    'Please complete a new check-in to refresh recommendations.',
  );

  // ── 4.5 Activities, progress and deletion ─────────────────────────────
  static const p01 = ErrorCode('P-01', 'This activity is no longer available.');
  static const p02 = ErrorCode('P-02', 'Completion not saved yet. Tap to retry.');
  static const p03 = ErrorCode('P-03', null);
  static const p04 = ErrorCode('P-04', 'Progress is temporarily unavailable.');
  static const p05 = ErrorCode(
    'P-05',
    'Deletion is being completed. You will receive confirmation when '
        'finished.',
  );
  static const p06 = ErrorCode(
    'P-06',
    "We couldn't create your export right now. Please try again later.",
  );

  // ── 4.6 General API and network ───────────────────────────────────────
  static const g01 =
      ErrorCode('G-01', 'Please check your details and try again.');
  static const g02 = ErrorCode('G-02', 'Please sign in again.');
  static const g03 = ErrorCode('G-03', "You don't have access to this.");
  static const g04 = ErrorCode('G-04', 'This item is no longer available.');
  static const g05 = ErrorCode(
    'G-05',
    'This changed somewhere else. Refresh to continue.',
  );
  static const g06 =
      ErrorCode('G-06', 'Too many requests. Please wait and try again.');
  static const g07 = ErrorCode(
    'G-07',
    'Something went wrong on our side. Please try again.',
  );
  static const g08 =
      ErrorCode('G-08', 'No connection. Check your internet and try again.');

  static const all = [
    a01, a02, a03, a04, a05, a06, a07, a08, a09, //
    c01, c02, c03, c04, c05, c06, //
    q01, q02, q03, q04, q05, q06, q07, q08, //
    r01, r02, r03, r04, r05, r06, //
    p01, p02, p03, p04, p05, p06, //
    g01, g02, g03, g04, g05, g06, g07, g08,
  ];

  static final Map<String, ErrorCode> _byCode = {
    for (final e in all) e.code: e,
  };

  /// The documented code, or null for anything not in the catalogue.
  static ErrorCode? lookup(String? code) =>
      code == null ? null : _byCode[code.trim().toUpperCase()];
}
