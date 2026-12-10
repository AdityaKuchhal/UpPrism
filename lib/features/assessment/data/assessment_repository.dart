import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';
import '../../onboarding/data/child_repository.dart';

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
    // A submitted one comes back only to finish scoring it (FT-030).
    if (row['status'] != 'in_progress' && row['status'] != 'submitted') {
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

/// What submit_assessment answered (FT-029).
class SubmittedAssessment {
  final String id;
  final String status;
  final DateTime submittedAt;

  /// It was already submitted, by an earlier tap or another device.
  final bool alreadySubmitted;

  const SubmittedAssessment({
    required this.id,
    required this.status,
    required this.submittedAt,
    this.alreadySubmitted = false,
  });

  factory SubmittedAssessment.fromRow(Map<String, dynamic> row) =>
      SubmittedAssessment(
        id: row['assessment_id'] as String,
        status: row['status'] as String,
        submittedAt: DateTime.parse(row['submitted_at'] as String),
        alreadySubmitted: row['already_submitted'] as bool? ?? false,
      );
}

/// One domain's result from score_assessment (FT-030), worked out on the
/// server from the submitted answers and the check-in's scoring version.
class DomainResult {
  final String domainCode;
  final double rawScore;
  final double maxScore;
  final double percentage;

  /// Emerging, Building or Consistent.
  final String displayLevel;
  final String explanation;

  /// Where suggest_priorities (FT-033) placed it: focus, still_building or
  /// strengths. Null on results that didn't come from it.
  final String? section;

  /// 1 to 3 for a suggested focus area, otherwise null.
  final int? focusRank;

  const DomainResult({
    required this.domainCode,
    required this.rawScore,
    required this.maxScore,
    required this.percentage,
    required this.displayLevel,
    required this.explanation,
    this.section,
    this.focusRank,
  });

  factory DomainResult.fromRow(Map<String, dynamic> row) => DomainResult(
    domainCode: row['domain_code'] as String,
    rawScore: (row['raw_score'] as num).toDouble(),
    maxScore: (row['max_score'] as num).toDouble(),
    percentage: (row['percentage'] as num).toDouble(),
    displayLevel: row['display_level'] as String,
    explanation: row['explanation'] as String,
    section: row['section'] as String?,
    focusRank: (row['focus_rank'] as num?)?.toInt(),
  );
}

/// The latest scored check-in for the parent's child, for the results
/// screen (FT-031).
class AssessmentResults {
  final String assessmentId;
  final String childId;
  final String? childName;
  final ChildGender? childGender;
  final DateTime submittedAt;
  final List<DomainResult> domains;

  const AssessmentResults({
    required this.assessmentId,
    required this.childId,
    required this.childName,
    this.childGender,
    required this.submittedAt,
    required this.domains,
  });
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

  /// Finalizes the check-in (FT-029). The server checks [answers] against
  /// what it saved and that every question is answered; submitting twice
  /// returns the first submission.
  Future<SubmittedAssessment> submit({
    required String assessmentId,
    required String questionBankVersionId,
    required String scoringVersionId,
    required Map<String, int> answers,
  });

  /// Scores a submitted check-in on the server (FT-030), or returns its
  /// stored results if it's already scored. Weakest domain first.
  Future<List<DomainResult>> score(String assessmentId);

  /// The stored results of the child's latest scored check-in, or null
  /// when there isn't one. Only reads, so retrying never resubmits.
  Future<AssessmentResults?> latestResults();

  /// Saves [domains] as the child's three focus areas, ranked in that order
  /// (FT-034). Saving the same three again changes nothing. Returns the
  /// saved domain codes by rank.
  Future<List<String>> savePriorities({
    required String assessmentId,
    required List<String> domains,
  });
}

/// supabase/migrations/20261211000000_start_assessment.sql
class SupabaseAssessmentRepository implements AssessmentRepository {
  const SupabaseAssessmentRepository();

  @override
  Future<StartedAssessment> start(String childId) async {
    final rows = await SupabaseService.client.rpc(
      'start_assessment',
      params: {'p_child_id': childId},
    );
    final list = rows as List;
    if (list.isEmpty) throw const FormatException('Start returned nothing');
    return StartedAssessment.fromRow(
      Map<String, dynamic>.from(list.first as Map),
    );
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

  /// supabase/migrations/20261214000000_submit_assessment.sql
  @override
  Future<SubmittedAssessment> submit({
    required String assessmentId,
    required String questionBankVersionId,
    required String scoringVersionId,
    required Map<String, int> answers,
  }) async {
    final rows = await SupabaseService.client.rpc(
      'submit_assessment',
      params: {
        'p_assessment_id': assessmentId,
        'p_question_bank_version_id': questionBankVersionId,
        'p_scoring_version_id': scoringVersionId,
        'p_answers': answers,
      },
    );
    final list = rows as List;
    if (list.isEmpty) throw const FormatException('Submit returned nothing');
    return SubmittedAssessment.fromRow(
      Map<String, dynamic>.from(list.first as Map),
    );
  }

  /// supabase/migrations/20261215000000_score_assessment.sql
  @override
  Future<List<DomainResult>> score(String assessmentId) async {
    final rows = await SupabaseService.client.rpc(
      'score_assessment',
      params: {'p_assessment_id': assessmentId},
    );
    return [
      for (final r in rows as List)
        DomainResult.fromRow(Map<String, dynamic>.from(r as Map)),
    ];
  }

  @override
  Future<AssessmentResults?> latestResults() async {
    final client = SupabaseService.client;
    final userId = SupabaseService.currentUser?.id;
    if (userId == null) return null;
    final link = await client
        .from('child_caregivers')
        .select('child_id, children(preferred_name, gender)')
        .eq('user_id', userId)
        .eq('is_active', true)
        .limit(1)
        .maybeSingle();
    if (link == null) return null;
    final assessment = await client
        .from('assessments')
        .select('id, submitted_at')
        .eq('child_id', link['child_id'] as String)
        .eq('status', 'scored')
        .order('completed_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (assessment == null) return null;
    final id = assessment['id'] as String;
    // Results with the server's suggested sections (FT-033).
    final rows = await client.rpc(
      'suggest_priorities',
      params: {'p_assessment_id': id},
    );
    final child = link['children'] as Map<String, dynamic>?;
    return AssessmentResults(
      assessmentId: id,
      childId: link['child_id'] as String,
      childName: child?['preferred_name'] as String?,
      childGender: ChildGender.fromValue(child?['gender'] as String?),
      submittedAt: DateTime.parse(assessment['submitted_at'] as String),
      domains: [
        for (final r in rows as List)
          DomainResult.fromRow(Map<String, dynamic>.from(r as Map)),
      ],
    );
  }

  @override
  Future<List<String>> savePriorities({
    required String assessmentId,
    required List<String> domains,
  }) async {
    final rows = await SupabaseService.client.rpc(
      'save_priorities',
      params: {'p_assessment_id': assessmentId, 'p_domains': domains},
    );
    return [for (final r in rows as List) (r as Map)['domain_code'] as String];
  }
}

final assessmentRepositoryProvider = Provider<AssessmentRepository>(
  (_) => const SupabaseAssessmentRepository(),
);

/// The draft the parent is answering now. Set when they tap Start.
final activeAssessmentProvider = StateProvider<StartedAssessment?>((_) => null);
