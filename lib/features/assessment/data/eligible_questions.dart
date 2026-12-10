import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';
import '../../onboarding/data/child_repository.dart';

/// One of the three answers, scored 0 to 2.
class AnswerOption {
  final int score;
  final String label;

  const AnswerOption(this.score, this.label);

  @override
  bool operator ==(Object other) =>
      other is AnswerOption && other.score == score && other.label == label;

  @override
  int get hashCode => Object.hash(score, label);
}

/// Fills the bank's {name}, {their} and {them} tokens (bank v2). The name
/// goes in last, so a name can't be read as a token.
String fillQuestionText(
  String text, {
  required String name,
  required String their,
  required String them,
}) => text
    .replaceAll('{their}', their)
    .replaceAll('{them}', them)
    .replaceAll('{name}', name);

/// [fillQuestionText] for a child: their preferred name (or "your child")
/// and the pronouns that go with [gender].
String fillForChild(String text, String? name, ChildGender? gender) =>
    fillQuestionText(
      text,
      name: (name == null || name.trim().isEmpty) ? 'your child' : name.trim(),
      their: switch (gender) {
        ChildGender.girl => 'her',
        ChildGender.boy => 'his',
        _ => 'their',
      },
      them: switch (gender) {
        ChildGender.girl => 'her',
        ChildGender.boy => 'him',
        _ => 'them',
      },
    );

/// A question from the versioned bank (FT-022).
class BankQuestion {
  final String id;
  final String key;
  final String domainCode;
  final int domainPosition;
  final String slotKey;
  final int fallbackLevel;
  final int sortOrder;
  final String prompt;

  /// One-line example shown under the question (bank v2). Null on v1.
  final String? helperText;

  /// The simpler step shown next when the answer scores
  /// [fallbackTriggerScore]. Null when there is none.
  final String? fallbackQuestionId;
  final int? fallbackTriggerScore;

  const BankQuestion({
    required this.id,
    required this.key,
    required this.domainCode,
    required this.domainPosition,
    required this.slotKey,
    required this.fallbackLevel,
    required this.sortOrder,
    required this.prompt,
    this.helperText,
    this.fallbackQuestionId,
    this.fallbackTriggerScore,
  });

  factory BankQuestion.fromRow(Map<String, dynamic> row) => BankQuestion(
    id: row['question_id'] as String,
    key: row['question_key'] as String,
    domainCode: row['domain_code'] as String,
    domainPosition: row['domain_position'] as int,
    slotKey: row['slot_key'] as String,
    fallbackLevel: row['fallback_level'] as int,
    sortOrder: row['sort_order'] as int,
    prompt: row['prompt'] as String,
    helperText: row['helper_text'] as String?,
    fallbackQuestionId: row['fallback_question_id'] as String?,
    fallbackTriggerScore: row['fallback_trigger_score'] as int?,
  );
}

/// A scoring slot: the primary question and its simpler fallback steps, in
/// order. Most slots have just the primary.
class QuestionSlot {
  final String key;
  final List<BankQuestion> steps;

  const QuestionSlot(this.key, this.steps);

  BankQuestion get primary => steps.first;
  String get domainCode => primary.domainCode;
}

/// The questions a check-in uses, bound to one bank version.
class EligibleQuestionSet {
  final String bankVersionId;
  final int ageMonths;
  final List<AnswerOption> answerOptions;

  /// In check-in order: domain, then slot, then fallback level.
  final List<BankQuestion> questions;

  /// One per slot, in check-in order. Fallback steps don't add slots.
  final List<QuestionSlot> slots;

  const EligibleQuestionSet._({
    required this.bankVersionId,
    required this.ageMonths,
    required this.answerOptions,
    required this.questions,
    required this.slots,
  });

  /// Builds the set from assessment_questions rows. Throws
  /// [FormatException] for anything a check-in couldn't safely run on:
  /// no rows, mixed versions, or a fallback that is missing, crosses a
  /// slot, skips a level or loops.
  factory EligibleQuestionSet.fromRows(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      throw const FormatException('No eligible questions');
    }
    final version = rows.first['question_bank_version_id'] as String;
    if (rows.any((r) => r['question_bank_version_id'] != version)) {
      throw const FormatException('Questions from more than one version');
    }

    final questions = rows.map(BankQuestion.fromRow).toList()
      ..sort((a, b) {
        for (final c in [
          a.domainPosition.compareTo(b.domainPosition),
          a.sortOrder.compareTo(b.sortOrder),
          a.fallbackLevel.compareTo(b.fallbackLevel),
          a.key.compareTo(b.key),
        ]) {
          if (c != 0) return c;
        }
        return 0;
      });

    final byId = {for (final q in questions) q.id: q};
    for (final q in questions) {
      final next = q.fallbackQuestionId;
      if (next == null) continue;
      final target = byId[next];
      if (target == null ||
          target.slotKey != q.slotKey ||
          target.fallbackLevel != q.fallbackLevel + 1) {
        throw FormatException('Bad fallback from ${q.key}');
      }
    }

    final slots = <QuestionSlot>[];
    for (final q in questions.where((q) => q.fallbackLevel == 0)) {
      final steps = [q];
      final seen = {q.id};
      var current = q;
      while (current.fallbackQuestionId != null) {
        current = byId[current.fallbackQuestionId]!;
        if (!seen.add(current.id)) {
          throw FormatException('Fallback loop in ${q.slotKey}');
        }
        steps.add(current);
      }
      slots.add(QuestionSlot(q.slotKey, steps));
    }
    final reached = slots.fold<int>(0, (n, s) => n + s.steps.length);
    if (reached != questions.length) {
      throw const FormatException('A fallback step has no primary question');
    }

    final options = (rows.first['answer_options'] as List)
        .map((o) => Map<String, dynamic>.from(o as Map))
        .map((o) => AnswerOption(o['score'] as int, o['label'] as String))
        .toList();

    return EligibleQuestionSet._(
      bankVersionId: version,
      ageMonths: rows.first['age_months'] as int,
      answerOptions: options,
      questions: questions,
      slots: slots,
    );
  }
}

abstract class QuestionBankRepository {
  /// Today's eligible questions for [childId], or, with [assessmentId],
  /// the ones that assessment started with.
  Future<EligibleQuestionSet> eligibleQuestions(
    String childId, {
    String? assessmentId,
  });
}

/// supabase/migrations/20261210000000_question_bank_v1.sql
class SupabaseQuestionBankRepository implements QuestionBankRepository {
  const SupabaseQuestionBankRepository();

  @override
  Future<EligibleQuestionSet> eligibleQuestions(
    String childId, {
    String? assessmentId,
  }) async {
    final rows = await SupabaseService.client.rpc(
      'assessment_questions',
      params: {'p_child_id': childId, 'p_assessment_id': assessmentId},
    );
    return EligibleQuestionSet.fromRows(
      (rows as List).map((r) => Map<String, dynamic>.from(r as Map)).toList(),
    );
  }
}

final questionBankRepositoryProvider = Provider<QuestionBankRepository>(
  (_) => const SupabaseQuestionBankRepository(),
);
