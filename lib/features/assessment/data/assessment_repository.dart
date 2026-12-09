import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';

/// The in-progress check-in for a child, bound to the question bank and
/// scoring versions it started on (FT-023).
class StartedAssessment {
  final String id;
  final String questionBankVersionId;
  final String scoringVersionId;
  final int childAgeMonths;
  final DateTime startedAt;

  /// An existing draft was returned instead of a new one.
  final bool resumed;

  /// An older draft was on content that has since changed, so it was set
  /// aside and this one started fresh (Security & Access Q-04).
  final bool restarted;

  const StartedAssessment({
    required this.id,
    required this.questionBankVersionId,
    required this.scoringVersionId,
    required this.childAgeMonths,
    required this.startedAt,
    this.resumed = false,
    this.restarted = false,
  });

  factory StartedAssessment.fromRow(Map<String, dynamic> row) {
    if (row['status'] != 'in_progress') {
      throw const FormatException('Start returned a closed assessment');
    }
    return StartedAssessment(
      id: row['assessment_id'] as String,
      questionBankVersionId: row['question_bank_version_id'] as String,
      scoringVersionId: row['scoring_version_id'] as String,
      childAgeMonths: row['child_age_months'] as int,
      startedAt: DateTime.parse(row['started_at'] as String),
      resumed: row['resumed'] as bool? ?? false,
      restarted: row['restarted'] as bool? ?? false,
    );
  }
}

abstract class AssessmentRepository {
  /// Creates the child's check-in, or returns the one already in progress.
  Future<StartedAssessment> start(String childId);

  /// Saves [score] for [questionId] (FT-025). Saving again changes the same
  /// answer. Returns when the server stored it.
  Future<DateTime> saveResponse({
    required String assessmentId,
    required String questionId,
    required int score,
  });

  /// The answers the server holds for [assessmentId]: score per question id.
  Future<Map<String, int>> responses(String assessmentId);
}

/// supabase/migrations/20261211000000_start_assessment.sql
class SupabaseAssessmentRepository implements AssessmentRepository {
  const SupabaseAssessmentRepository();

  @override
  Future<StartedAssessment> start(String childId) async {
    final rows = await SupabaseService.client
        .rpc('start_assessment', params: {'p_child_id': childId});
    final list = rows as List;
    if (list.isEmpty) throw const FormatException('Start returned nothing');
    return StartedAssessment.fromRow(Map<String, dynamic>.from(list.first as Map));
  }

  /// supabase/migrations/20261213000000_save_assessment_response.sql
  @override
  Future<DateTime> saveResponse({
    required String assessmentId,
    required String questionId,
    required int score,
  }) async {
    final savedAt = await SupabaseService.client.rpc(
      'save_assessment_response',
      params: {
        'p_assessment_id': assessmentId,
        'p_question_id': questionId,
        'p_score': score,
      },
    );
    return DateTime.parse(savedAt as String);
  }

  @override
  Future<Map<String, int>> responses(String assessmentId) async {
    final rows = await SupabaseService.client
        .from('assessment_responses')
        .select('question_id, score')
        .eq('assessment_id', assessmentId);
    return {
      for (final r in rows) r['question_id'] as String: r['score'] as int,
    };
  }
}

final assessmentRepositoryProvider = Provider<AssessmentRepository>(
  (_) => const SupabaseAssessmentRepository(),
);

/// The draft the parent is answering now. Set when they tap Start.
final activeAssessmentProvider = StateProvider<StartedAssessment?>((_) => null);
