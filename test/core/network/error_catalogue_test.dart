// FT-071: the Security & Access v2 §4 catalogue.
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/core/network/app_error.dart';
import 'package:upprism/core/network/error_catalogue.dart';
import 'package:upprism/features/auth/domain/auth_failure.dart';

void main() {
  test('has every documented code, once', () {
    final counts = {'A': 9, 'C': 6, 'Q': 8, 'R': 6, 'P': 6, 'G': 8};
    for (final MapEntry(key: prefix, value: n) in counts.entries) {
      final codes = ErrorCatalogue.all
          .where((e) => e.code.startsWith('$prefix-'))
          .map((e) => e.code)
          .toList();
      expect(codes, [for (var i = 1; i <= n; i++) '$prefix-0$i'],
          reason: prefix);
    }
    expect(ErrorCatalogue.all.map((e) => e.code).toSet(),
        hasLength(ErrorCatalogue.all.length));
  });

  test('every code maps to a typed error in its area', () {
    for (final entry in ErrorCatalogue.all) {
      final error = AppError.fromCatalogue(entry, requestId: 'r');
      expect(error.code, entry.code);
      expect(error.requestId, 'r');
      final expected = switch (entry.area) {
        ErrorArea.auth => isA<AuthApiError>(),
        ErrorArea.child => isA<ChildApiError>(),
        ErrorArea.assessment => isA<AssessmentApiError>(),
        ErrorArea.recommendation => isA<RecommendationApiError>(),
        ErrorArea.progress => isA<ProgressApiError>(),
        ErrorArea.general => isNot(isA<CodedApiError>()),
      };
      expect(error, expected, reason: entry.code);
      if (entry.isVisible) {
        expect(error.message, entry.message, reason: entry.code);
      } else {
        expect(error.isSilent, isTrue, reason: entry.code);
      }
    }
  });

  test('general codes match the fixed status messages', () {
    for (final entry in ErrorCatalogue.all
        .where((e) => e.area == ErrorArea.general)) {
      expect(AppError.fromCatalogue(entry).message, entry.message,
          reason: entry.code);
    }
  });

  test('lookup is forgiving about case and spaces, strict about unknowns', () {
    expect(ErrorCatalogue.lookup(' a-03 '), same(ErrorCatalogue.a03));
    expect(ErrorCatalogue.lookup('A-10'), isNull);
    expect(ErrorCatalogue.lookup('INTERNAL'), isNull);
    expect(ErrorCatalogue.lookup(null), isNull);
  });

  test('A codes give the matching inline auth failure', () {
    for (final entry
        in ErrorCatalogue.all.where((e) => e.area == ErrorArea.auth)) {
      expect(AuthFailure.fromCode(entry.code).code, entry.code,
          reason: entry.code);
    }
    expect(AuthFailure.fromCode('A-03').message, ErrorCatalogue.a03.message);
    expect(AuthFailure.fromCode('Z-99'), same(AuthFailure.unknown));
  });
}
