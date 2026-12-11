// FT-023: start_assessment rows.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/features/assessment/data/assessment_repository.dart';

Map<String, dynamic> _row({
  String status = 'in_progress',
  bool resumed = false,
  bool restarted = false,
}) => {
  'assessment_id': 'a1',
  'status': status,
  'question_bank_version_id': 'bank-v1',
  'scoring_version_id': 'scoring-v1',
  'child_age_months': 24,
  'started_at': '2026-12-08T20:00:00+00:00',
  'resumed': resumed,
  'restarted': restarted,
};

void main() {
  test('a new draft binds both versions and the frozen age', () {
    final a = StartedAssessment.fromRow(_row());
    expect(
      (a.id, a.questionBankVersionId, a.scoringVersionId, a.childAgeMonths),
      ('a1', 'bank-v1', 'scoring-v1', 24),
    );
    expect(a.startedAt, DateTime.utc(2026, 12, 8, 20));
    expect((a.resumed, a.restarted), (false, false));
  });

  test('resumed and restarted come through', () {
    expect(StartedAssessment.fromRow(_row(resumed: true)).resumed, isTrue);
    expect(StartedAssessment.fromRow(_row(restarted: true)).restarted, isTrue);
  });

  test('a scored or abandoned assessment is never taken as a draft', () {
    for (final status in ['scored', 'abandoned']) {
      expect(
        () => StartedAssessment.fromRow(_row(status: status)),
        throwsFormatException,
        reason: status,
      );
    }
  });

  test('a submitted one comes back to finish scoring (FT-030)', () {
    expect(StartedAssessment.fromRow(_row(status: 'submitted')).id, isNotEmpty);
  });

  test('the migration keeps one draft per child and never reopens', () {
    final sql = File('supabase/migrations/20261211000000_start_assessment.sql')
        .readAsStringSync();
    expect(
      sql,
      contains("ON assessments (child_id)\n    WHERE status = 'in_progress'"),
    );
    expect(sql, contains("a.status = 'in_progress'"));
    expect(sql, isNot(contains("SET status = 'in_progress'")));
  });
}
