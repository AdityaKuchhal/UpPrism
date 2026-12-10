import '../data/eligible_questions.dart';

/// One answered question in a domain's "What you've seen" list (FT-032).
class SeenSkill {
  final String questionId;
  final String prompt;
  final int score;

  /// A simpler step, asked because the step before it got Not yet.
  final bool simplerStep;

  const SeenSkill({
    required this.questionId,
    required this.prompt,
    required this.score,
    required this.simplerStep,
  });

  /// The answer as the parent gave it: Not yet, Sometimes or Consistently.
  String get answer => switch (score) {
    2 => 'Consistently',
    1 => 'Sometimes',
    _ => 'Not yet',
  };
}

/// What the parent answered for [domainCode], in questionnaire order. Each
/// slot gives its first question and any simpler steps the answers led to.
/// Only questions with a saved answer are listed, so nothing is guessed.
List<SeenSkill> seenSkills({
  required EligibleQuestionSet questions,
  required Map<String, int> answers,
  required String domainCode,
}) => [
  for (final slot in questions.slots)
    if (slot.domainCode == domainCode)
      for (final step in slot.steps)
        if (answers[step.id] case final score?)
          SeenSkill(
            questionId: step.id,
            prompt: step.prompt,
            score: score,
            simplerStep: step.fallbackLevel > 0,
          ),
];
