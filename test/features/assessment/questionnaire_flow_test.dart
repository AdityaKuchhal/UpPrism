// FT-024: domain order, "of 40" progress and back/next navigation.
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/features/assessment/data/eligible_questions.dart';
import 'package:upprism/features/assessment/domain/questionnaire_flow.dart';

const _options = [
  {'score': 0, 'label': 'Not yet'},
  {'score': 1, 'label': 'Sometimes'},
  {'score': 2, 'label': 'Consistently'},
];

Map<String, dynamic> _row(
  String key,
  String domain,
  int position,
  String slot, {
  int level = 0,
  int order = 1,
  String? fallback,
}) => {
  'question_bank_version_id': 'v1',
  'age_months': 30,
  'question_id': 'id-$key',
  'question_key': key,
  'domain_code': domain,
  'domain_position': position,
  'slot_key': slot,
  'fallback_level': level,
  'sort_order': order,
  'prompt': 'Prompt $key',
  'fallback_question_id': fallback == null ? null : 'id-$fallback',
  'fallback_trigger_score': fallback == null ? null : 0,
  'answer_options': _options,
};

/// Five questions in each of the seven regular domains, then five
/// Communication slots, the first with two simpler steps: 40 slots.
EligibleQuestionSet _bank() {
  final rows = <Map<String, dynamic>>[];
  for (var d = 0; d < 7; d++) {
    final code = QuestionnaireFlow.domains[d].code;
    for (var i = 1; i <= 5; i++) {
      rows.add(_row('$code$i', code, d + 1, '$code.$i', order: i));
    }
  }
  rows
    ..add(_row('c1a', 'communication', 8, 'c.1', fallback: 'c1b'))
    ..add(_row('c1b', 'communication', 8, 'c.1', level: 1, fallback: 'c1c'))
    ..add(_row('c1c', 'communication', 8, 'c.1', level: 2));
  for (var i = 2; i <= 5; i++) {
    rows.add(_row('c$i', 'communication', 8, 'c.$i', order: i));
  }
  return EligibleQuestionSet.fromRows(rows.reversed.toList());
}

/// Answers every screen with [score] until the last question.
void _answerAll(QuestionnaireFlow f, int score) {
  while (true) {
    f.answer(score);
    if (f.isLastQuestion) return;
    f.next();
  }
}

void main() {
  test('domains run in the spec order', () {
    expect(QuestionnaireFlow.domains.map((d) => d.name), [
      'Fine Motor',
      'Gross Motor',
      'Daily Living',
      'Sensory',
      'Attention & Play',
      'Cognitive',
      'Social & Emotional',
      'Communication',
    ]);
    final f = QuestionnaireFlow(_bank());
    expect(f.domain.name, 'Fine Motor');
    expect(f.domainIndex, 0);
  });

  test('starts at question 1 of 40 with about 10 minutes left', () {
    final f = QuestionnaireFlow(_bank());
    expect(f.questionNumber, 1);
    expect(f.total, 40);
    expect(f.minutesLeft, 10);
    expect(f.canGoBack, isFalse);
    expect(f.canGoNext, isFalse);
    expect(f.next(), isFalse);
  });

  test('Next needs an answer, and the last question of a domain says so', () {
    final f = QuestionnaireFlow(_bank());
    for (var i = 1; i < 5; i++) {
      f.answer(2);
      expect(f.isLastInDomain, isFalse);
      expect(f.next(), isTrue);
    }
    f.answer(1);
    expect(f.isLastInDomain, isTrue);
    f.next();
    expect(f.domain.name, 'Gross Motor');
    expect(f.questionNumber, 6);
    expect(f.domainProgress.first, 1.0);
    expect(f.answeredCount, 5);
  });

  test('back keeps earlier answers', () {
    final f = QuestionnaireFlow(_bank())
      ..answer(0)
      ..next()
      ..answer(2)
      ..next();
    expect(f.back(), isTrue);
    expect(f.selected, 2);
    expect(f.back(), isTrue);
    expect(f.selected, 0);
    expect(f.back(), isFalse);
  });

  test('a simpler step stays inside its slot and out of the count', () {
    final f = QuestionnaireFlow(_bank())..goToSlot(35);
    expect(f.domain.name, 'Communication');
    expect(f.questionNumber, 36);
    f.answer(0);
    expect(f.nextIsSimplerStep, isTrue);
    expect(f.isLastInDomain, isFalse);
    f.next();
    expect(f.isSimplerStep, isTrue);
    expect(f.questionNumber, 36);
    expect(f.earlierStep!.key, 'c1a');
    f.answer(1);
    f.next();
    expect(f.questionNumber, 37);
    expect(f.isSimplerStep, isFalse);

    // Back returns to the simpler step that was reached.
    f.back();
    expect(f.question.key, 'c1b');
    expect(f.selected, 1);

    // Changing the first answer drops the simpler steps.
    f
      ..back()
      ..answer(2);
    expect(f.answers.containsKey('id-c1b'), isFalse);
    expect(f.nextIsSimplerStep, isFalse);
  });

  test('a slot with a pending simpler step is not complete', () {
    final f = QuestionnaireFlow(_bank());
    _answerAll(f, 2);
    expect(f.isComplete, isTrue);
    f
      ..goToSlot(35)
      ..answer(0);
    expect(f.isComplete, isFalse);
    expect(f.firstIncompleteSlot, 35);
    expect(f.answeredCount, 39);
  });

  test('the last question finishes only when every slot is answered', () {
    final f = QuestionnaireFlow(_bank());
    _answerAll(f, 1);
    expect(f.questionNumber, 40);
    expect(f.isLastQuestion, isTrue);
    expect(f.isComplete, isTrue);
    expect(f.minutesLeft, 0);
    expect(f.next(), isFalse);
  });

  test('a saved position resumes at the same question', () {
    final f = QuestionnaireFlow(_bank());
    for (var i = 0; i < 17; i++) {
      f
        ..answer(2)
        ..next();
    }
    final restored = QuestionnaireFlow.fromJson(_bank(), f.toJson());
    expect(restored.questionNumber, 18);
    expect(restored.answeredCount, 17);
    expect(restored.selected, isNull);
  });

  test('a position from another bank version starts over', () {
    final json =
        (QuestionnaireFlow(_bank())
              ..answer(2)
              ..next())
            .toJson()
          ..['bank'] = 'v0';
    final restored = QuestionnaireFlow.fromJson(_bank(), json);
    expect(restored.questionNumber, 1);
    expect(restored.answers, isEmpty);
  });

  test('a saved simpler step that is no longer reachable steps back', () {
    final restored = QuestionnaireFlow.fromJson(_bank(), {
      'bank': 'v1',
      'answers': {'id-c1a': 2},
      'slot': 35,
      'step': 2,
    });
    expect(restored.question.key, 'c1a');
  });
  group('resume (FT-026)', () {
    test('without a device copy, opens at the first unanswered question', () {
      final r = QuestionnaireFlow.resume(
        _bank(),
        server: {'id-fine_motor1': 2, 'id-fine_motor2': 1},
      );
      expect(r.flow.questionNumber, 3);
      expect(r.flow.answers, {'id-fine_motor1': 2, 'id-fine_motor2': 1});
      expect(r.pending, isEmpty);
    });

    test('the server wins over a confirmed device answer', () {
      final r = QuestionnaireFlow.resume(
        _bank(),
        server: {'id-fine_motor1': 0},
        local: {
          'bank': 'v1',
          'answers': {'id-fine_motor1': 2},
          'pending': <String, int>{},
          'slot': 1,
          'step': 0,
        },
      );
      expect(r.flow.answers['id-fine_motor1'], 0);
      expect(r.flow.questionNumber, 2);
      expect(r.pending, isEmpty);
    });

    test('unconfirmed and missing device answers are kept and resent', () {
      final r = QuestionnaireFlow.resume(
        _bank(),
        server: {'id-fine_motor1': 0},
        local: {
          'bank': 'v1',
          'answers': {'id-fine_motor1': 2, 'id-fine_motor2': 1},
          'pending': {'id-fine_motor1': 2},
          'slot': 2,
          'step': 0,
        },
      );
      expect(r.flow.answers, {'id-fine_motor1': 2, 'id-fine_motor2': 1});
      expect(r.pending, {'id-fine_motor1': 2, 'id-fine_motor2': 1});
      expect(r.flow.questionNumber, 3);
    });

    test('a device copy from another bank version is ignored', () {
      final r = QuestionnaireFlow.resume(
        _bank(),
        server: {'id-fine_motor1': 1},
        local: {
          'bank': 'old',
          'answers': {'id-fine_motor2': 2},
          'pending': {'id-fine_motor2': 2},
          'slot': 5,
        },
      );
      expect(r.flow.answers, {'id-fine_motor1': 1});
      expect(r.pending, isEmpty);
      expect(r.flow.questionNumber, 2);
    });

    test('a simpler step the earlier answer no longer leads to is dropped', () {
      final r = QuestionnaireFlow.resume(
        _bank(),
        server: {'id-c1a': 2, 'id-c1b': 0},
      );
      expect(r.flow.answers, {'id-c1a': 2});
    });
  });
  group('fallback chain (FT-027)', () {
    test('lists the earlier steps on a simpler step', () {
      final f = QuestionnaireFlow(_bank());
      f.goToSlot(35);
      expect(f.question.key, 'c1a');
      expect(f.earlierSteps, isEmpty);
      f
        ..answer(0)
        ..next()
        ..answer(0)
        ..next();
      expect(f.question.key, 'c1c');
      expect(f.earlierSteps.map((q) => q.key), ['c1a', 'c1b']);
      expect(f.questionNumber, 36);
    });

    test('flags the move into Communication only from the domain before', () {
      final f = QuestionnaireFlow(_bank());
      f.goToSlot(33);
      expect(f.nextEntersCommunication, isFalse);
      f
        ..answer(2)
        ..next();
      expect(f.question.domainCode, 'social_emotional');
      expect(f.nextEntersCommunication, isTrue);
      f
        ..answer(2)
        ..next()
        ..answer(2);
      expect(f.question.key, 'c1a');
      expect(f.nextEntersCommunication, isFalse);
    });
  });
  group('review (FT-028)', () {
    test('counts per domain and opens a domain at its first question', () {
      final f = QuestionnaireFlow(_bank());
      expect(f.domainCounts.first, (done: 0, total: 5));
      f
        ..answer(2)
        ..next()
        ..answer(1);
      expect(f.domainCounts.first, (done: 2, total: 5));
      expect(f.domainCounts.last.total, 5);
      expect(f.firstSlotOfDomain(7), 35);

      f
        ..goToSlot(35)
        ..answer(0)
        ..next();
      expect(f.question.key, 'c1b');
      f.goToSlot(35, firstStep: true);
      expect(f.question.key, 'c1a');
      f.goToSlot(35);
      expect(f.question.key, 'c1b');
    });
  });
}
