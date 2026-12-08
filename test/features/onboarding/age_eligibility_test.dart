// FT-019: Age & assessment eligibility. Same rule as child_age_months()
// in supabase/migrations/20261208000000_age_eligibility.sql.
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/features/onboarding/data/child_repository.dart';

int _months(DateTime dob, DateTime on) => ChildAge.of(dob, on)!.totalMonths;

void main() {
  group('age in months', () {
    test('a month counts on the day it comes round', () {
      final dob = DateTime(2024, 3, 14);
      expect(_months(dob, DateTime(2024, 4, 13)), 0);
      expect(_months(dob, DateTime(2024, 4, 14)), 1);
    });

    test('month-end birthdays wait for the same day number', () {
      final dob = DateTime(2025, 1, 31);
      expect(_months(dob, DateTime(2025, 2, 28)), 0);
      expect(_months(dob, DateTime(2025, 3, 30)), 1);
      expect(_months(dob, DateTime(2025, 3, 31)), 2);
    });

    test('leap-day birthdays turn one on 1 March', () {
      final dob = DateTime(2024, 2, 29);
      expect(_months(dob, DateTime(2025, 2, 28)), 11);
      expect(_months(dob, DateTime(2025, 3, 1)), 12);
    });

    test('time of day does not matter', () {
      expect(
        _months(DateTime(2024, 3, 14, 23, 59), DateTime(2025, 3, 14, 0, 1)),
        12,
      );
    });
  });

  group('supported range is 12 to 71 months', () {
    final dob = DateTime(2020, 6, 15);

    bool supportedOn(DateTime day) => ChildAge.of(dob, day)!.isSupported;

    test('the day before turning one is not supported', () {
      expect(supportedOn(DateTime(2021, 6, 14)), isFalse);
    });

    test('first birthday is supported', () {
      expect(supportedOn(DateTime(2021, 6, 15)), isTrue);
    });

    test('the day before turning six is still supported', () {
      expect(_months(dob, DateTime(2026, 6, 14)), 71);
      expect(supportedOn(DateTime(2026, 6, 14)), isTrue);
    });

    test('sixth birthday is not supported', () {
      expect(supportedOn(DateTime(2026, 6, 15)), isFalse);
    });

    test('a future date of birth has no age', () {
      expect(ChildAge.of(DateTime(2026, 6, 16), DateTime(2026, 6, 15)), isNull);
    });
  });

  group('legacy question set', () {
    String group(int years, int months) =>
        ChildAge(years, months).legacyAgeGroup;

    test('each year maps to its band', () {
      expect(group(1, 0), '1-2');
      expect(group(2, 11), '2-3');
      expect(group(3, 6), '3-4');
      expect(group(4, 0), '4-5');
    });

    test('five-year-olds use the oldest band', () {
      expect(group(5, 11), '4-5');
    });
  });

  group('server eligibility', () {
    test('a supported child with an active bank can start', () {
      final e = AssessmentEligibility.fromRow({
        'age_months': 30,
        'supported': true,
        'question_bank_version_id': 'v1',
      });
      expect(
        (e.ageMonths, e.canStart, e.questionBankVersionId),
        (30, true, 'v1'),
      );
    });

    test('an unsupported age cannot start', () {
      final e = AssessmentEligibility.fromRow({
        'age_months': 72,
        'supported': false,
        'question_bank_version_id': null,
      });
      expect(e.canStart, isFalse);
    });

    test('no active bank means no start', () {
      final e = AssessmentEligibility.fromRow({
        'age_months': 30,
        'supported': true,
        'question_bank_version_id': null,
      });
      expect(e.canStart, isFalse);
    });
  });
}
