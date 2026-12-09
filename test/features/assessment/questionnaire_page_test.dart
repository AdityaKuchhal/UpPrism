// FT-025: answer selection and saving as the parent taps.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/features/assessment/data/assessment_repository.dart';
import 'package:upprism/features/assessment/data/eligible_questions.dart';
import 'package:upprism/features/assessment/data/questionnaire_draft_store.dart';
import 'package:upprism/features/assessment/presentation/pages/questionnaire_page.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';

class _Saved {
  final String assessmentId;
  final String questionId;
  final int score;
  _Saved(this.assessmentId, this.questionId, this.score);
  @override
  String toString() => '$questionId=$score';
}

class _FakeAssessments implements AssessmentRepository {
  final saved = <_Saved>[];
  Map<String, int> server = {};
  bool offline = false;

  @override
  Future<StartedAssessment> start(String childId) => throw UnimplementedError();

  @override
  Future<DateTime> saveResponse({
    required String assessmentId,
    required String questionId,
    required int score,
  }) async {
    if (offline) throw Exception('offline');
    saved.add(_Saved(assessmentId, questionId, score));
    return DateTime(2026);
  }

  @override
  Future<Map<String, int>> responses(String assessmentId) async => server;
}

class _FakeBank implements QuestionBankRepository {
  @override
  Future<EligibleQuestionSet> eligibleQuestions(
    String childId, {
    String? assessmentId,
  }) async => EligibleQuestionSet.fromRows([
    for (final (i, key) in ['fm1', 'fm2'].indexed)
      {
        'question_bank_version_id': 'v2',
        'age_months': 30,
        'question_id': 'id-$key',
        'question_key': key,
        'domain_code': 'fine_motor',
        'domain_position': 1,
        'slot_key': 'fm.$i',
        'fallback_level': 0,
        'sort_order': i + 1,
        'prompt': 'Does {name} stack blocks $i?',
        'helper_text': 'Like a small tower.',
        'fallback_question_id': null,
        'fallback_trigger_score': null,
        'answer_options': [
          {'score': 0, 'label': 'Not yet'},
          {'score': 1, 'label': 'Sometimes'},
          {'score': 2, 'label': 'Consistently'},
        ],
      },
  ]);
}

void main() {
  late _FakeAssessments assessments;

  Future<void> open(
    WidgetTester tester, {
    Map<String, int> server = const {},
    bool offline = false,
  }) async {
    SharedPreferences.setMockInitialValues({
      'assessmentIntroStarted:child-1': true,
    });
    assessments = _FakeAssessments()
      ..server = server
      ..offline = offline;
    final container = ProviderContainer(overrides: [
      assessmentRepositoryProvider.overrideWithValue(assessments),
      questionBankRepositoryProvider.overrideWithValue(_FakeBank()),
    ]);
    addTearDown(container.dispose);
    final now = DateTime.now();
    container.read(childNotifierProvider.notifier).setChild(ChildModel(
      id: 'child-1',
      parentId: 'parent-1',
      name: 'Maya',
      dateOfBirth: DateTime(now.year - 2, now.month - 6, 1),
      gender: 'girl',
      ageGroup: '2-3',
      createdAt: now,
      updatedAt: now,
    ));
    container.read(activeAssessmentProvider.notifier).state = StartedAssessment(
      id: 'draft-1',
      questionBankVersionId: 'v2',
      scoringVersionId: 'scoring-v1',
      childAgeMonths: 30,
      startedAt: now,
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: QuestionnairePage()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('Next with no answer says why and moves nowhere', (tester) async {
    await open(tester);
    expect(find.text('Does Maya stack blocks 0?'), findsOneWidget);
    expect(find.text('Pick an answer to continue'), findsNothing);

    await tester.tap(find.text('Next question'));
    await tester.pumpAndSettle();
    expect(find.text('Pick an answer to continue'), findsOneWidget);
    expect(find.text('Question 1 of 2'), findsOneWidget);

    await tester.tap(find.text('Sometimes'));
    await tester.pumpAndSettle();
    expect(find.text('Pick an answer to continue'), findsNothing);
  });

  testWidgets('each tap saves; one answer selected at a time', (tester) async {
    await open(tester);

    await tester.tap(find.text('Sometimes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Consistently'));
    await tester.pumpAndSettle();

    expect(assessments.saved.map((s) => '$s'), ['id-fm1=1', 'id-fm1=2']);
    expect(assessments.saved.every((s) => s.assessmentId == 'draft-1'), isTrue);
    final selected = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .where((s) => s.properties.selected == true)
        .toList();
    expect(selected, hasLength(1));
    expect(selected.single.properties.label, startsWith('Consistently'));

    await tester.tap(find.text('Next question'));
    await tester.pumpAndSettle();
    expect(find.text('Question 2 of 2'), findsOneWidget);
  });
  testWidgets('resumes at the first question the server has no answer for',
      (tester) async {
    await open(tester, server: {'id-fm1': 2});
    expect(find.text('Question 2 of 2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Question 1 of 2'), findsOneWidget);
    final selected = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .where((s) => s.properties.selected == true);
    expect(selected.single.properties.label, startsWith('Consistently'));
  });

  testWidgets('Saved only after the server confirms; Retry when it fails',
      (tester) async {
    await open(tester, offline: true);
    expect(find.text('Saved'), findsNothing);

    await tester.tap(find.text('Sometimes'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    expect(assessments.saved, isEmpty);

    // Moving on is never blocked by a failed save.
    await tester.tap(find.text('Next question'));
    await tester.pumpAndSettle();
    expect(find.text('Question 2 of 2'), findsOneWidget);

    assessments.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(assessments.saved.map((s) => '$s'), ['id-fm1=1']);
  });
  test('sign-out cleanup drops every draft and nothing else', () async {
    SharedPreferences.setMockInitialValues({
      'questionnaireFlow:a': '{}',
      'questionnaireFlow:b': '{}',
      'themeMode': 'dark',
    });
    await QuestionnaireDraftStore.clearAll();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'themeMode'});
  });
}
