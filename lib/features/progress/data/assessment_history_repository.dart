import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';
import '../../assessment/data/assessment_repository.dart';

/// One scored questionnaire (FT-050), with the results stored when it was
/// scored. Nothing here is recalculated with today's rules.
class QuestionnaireRecord {
  final String assessmentId;

  /// 1 for the first questionnaire, 2 for the second, and so on.
  final int number;
  final DateTime submittedAt;
  final DateTime completedAt;

  /// The question bank and scoring rules it was scored with.
  final String questionBankVersion;
  final String scoringVersion;

  /// All eight areas, lowest first.
  final List<DomainResult> domains;

  /// Its three strongest areas, strongest first.
  final List<String> strongest;

  /// The focus areas in force until the next questionnaire, by rank.
  final List<String> focus;

  const QuestionnaireRecord({
    required this.assessmentId,
    required this.number,
    required this.submittedAt,
    required this.completedAt,
    required this.questionBankVersion,
    required this.scoringVersion,
    required this.domains,
    required this.strongest,
    required this.focus,
  });

  factory QuestionnaireRecord.fromJson(Map<String, dynamic> j) =>
      QuestionnaireRecord(
        assessmentId: j['assessment_id'] as String,
        number: (j['number'] as num).toInt(),
        submittedAt: DateTime.parse(
          (j['submitted_at'] ?? j['completed_at']) as String,
        ),
        completedAt: DateTime.parse(j['completed_at'] as String),
        questionBankVersion: j['question_bank_version'] as String,
        scoringVersion: j['scoring_version'] as String,
        domains: [
          for (final d in j['domains'] as List)
            _domain(Map<String, dynamic>.from(d as Map)),
        ],
        strongest: [for (final c in j['strongest'] as List) c as String],
        focus: [for (final c in j['focus'] as List) c as String],
      );

  static DomainResult _domain(Map<String, dynamic> d) => DomainResult(
    domainCode: d['domain_code'] as String,
    rawScore: (d['raw_score'] as num).toDouble(),
    maxScore: (d['max_score'] as num).toDouble(),
    percentage: (d['percentage'] as num?)?.toDouble() ?? 0,
    displayLevel: d['display_level'] as String? ?? '',
    explanation: d['explanation'] as String? ?? '',
  );
}

/// A questionnaire that was started but isn't scored yet.
class UnfinishedQuestionnaire {
  final String assessmentId;

  /// in_progress, or submitted and waiting to be scored.
  final String status;
  final DateTime startedAt;
  final int answered;

  const UnfinishedQuestionnaire({
    required this.assessmentId,
    required this.status,
    required this.startedAt,
    required this.answered,
  });

  factory UnfinishedQuestionnaire.fromJson(Map<String, dynamic> j) =>
      UnfinishedQuestionnaire(
        assessmentId: j['assessment_id'] as String,
        status: j['status'] as String,
        startedAt: DateTime.parse(j['started_at'] as String),
        answered: (j['answered'] as num).toInt(),
      );
}

class AssessmentHistory {
  /// Newest first.
  final List<QuestionnaireRecord> scored;
  final List<UnfinishedQuestionnaire> unfinished;

  const AssessmentHistory({required this.scored, required this.unfinished});

  QuestionnaireRecord? get latest => scored.isEmpty ? null : scored.first;

  factory AssessmentHistory.fromJson(Map<String, dynamic> j) =>
      AssessmentHistory(
        scored: [
          for (final r in j['scored'] as List)
            QuestionnaireRecord.fromJson(Map<String, dynamic>.from(r as Map)),
        ],
        unfinished: [
          for (final r in j['unfinished'] as List)
            UnfinishedQuestionnaire.fromJson(
              Map<String, dynamic>.from(r as Map),
            ),
        ],
      );
}

abstract class AssessmentHistoryRepository {
  /// Every questionnaire for [childId]: scored ones with their stored
  /// results, and unfinished ones kept apart.
  Future<AssessmentHistory> history(String childId);
}

class SupabaseAssessmentHistoryRepository
    implements AssessmentHistoryRepository {
  const SupabaseAssessmentHistoryRepository();

  @override
  Future<AssessmentHistory> history(String childId) async {
    final json = await SupabaseService.client.rpc(
      'assessment_history',
      params: {'p_child_id': childId},
    );
    return AssessmentHistory.fromJson(Map<String, dynamic>.from(json as Map));
  }
}

final assessmentHistoryRepositoryProvider =
    Provider<AssessmentHistoryRepository>(
      (_) => const SupabaseAssessmentHistoryRepository(),
    );

/// Set when leaving a repeat check-in part way, so Progress opens on
/// Development, where it was started.
final progressOpensDevelopmentProvider = StateProvider<bool>((_) => false);

final assessmentHistoryProvider = FutureProvider.autoDispose
    .family<AssessmentHistory, String>(
      (ref, childId) =>
          ref.watch(assessmentHistoryRepositoryProvider).history(childId),
    );
