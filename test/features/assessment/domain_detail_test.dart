// FT-032: domain detail, opened from any section of the results.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/core/router/app_routes.dart';
import 'package:upprism/features/activities/data/activity_repository.dart';
import 'package:upprism/features/assessment/data/assessment_repository.dart';
import 'package:upprism/features/assessment/data/eligible_questions.dart';
import 'package:upprism/features/assessment/domain/seen_skills.dart';
import 'package:upprism/features/assessment/presentation/pages/results_page.dart';
import 'package:upprism/features/onboarding/data/child_repository.dart';

import '../../helpers/a11y.dart';

Map<String, dynamic> _q(
  String id,
  String domain,
  int position,
  String slot,
  String prompt, {
  int level = 0,
  String? next,
}) => {
  'question_bank_version_id': 'bank-2',
  'age_months': 24,
  'answer_options': [
    {'score': 0, 'label': 'Not yet'},
    {'score': 1, 'label': 'Sometimes'},
    {'score': 2, 'label': 'Consistently'},
  ],
  'question_id': id,
  'question_key': id,
  'domain_code': domain,
  'domain_position': position,
  'slot_key': slot,
  'fallback_level': level,
  'sort_order': 1,
  'prompt': prompt,
  'helper_text': null,
  'fallback_question_id': next,
  'fallback_trigger_score': next == null ? null : 0,
};

final _questions = EligibleQuestionSet.fromRows([
  _q(
    'c1',
    'communication',
    1,
    'comm_a',
    'Does {name} say 10 to 20 words?',
    next: 'c1b',
  ),
  _q(
    'c1b',
    'communication',
    1,
    'comm_a',
    'Does {name} say 1 to 3 words?',
    level: 1,
  ),
  _q(
    'c2',
    'communication',
    1,
    'comm_b',
    'Does {name} respond to {their} name?',
  ),
  _q('s1', 'sensory', 2, 'sen_a', 'Does {name} cope with loud noises?'),
]);

DomainResult _r(
  String code,
  double pct,
  String level, [
  String section = 'still_building',
  int? rank,
]) => DomainResult(
  domainCode: code,
  rawScore: pct / 10,
  maxScore: 10,
  percentage: pct,
  displayLevel: level,
  explanation: '$code summary.',
  section: section,
  focusRank: rank,
);

final _domains = [
  _r('communication', 20, 'Emerging', 'focus', 1),
  _r('cognitive', 30, 'Emerging', 'focus', 2),
  _r('daily_living', 35, 'Emerging', 'focus', 3),
  _r('fine_motor', 60, 'Building'),
  _r('attention_play', 65, 'Building'),
  _r('gross_motor', 80, 'Consistent', 'strengths'),
  _r('social_emotional', 90, 'Consistent', 'strengths'),
  _r('sensory', 100, 'Consistent', 'strengths'),
];

class _FakeAssessments implements AssessmentRepository {
  @override
  Future<List<String>> savePriorities({
    required String assessmentId,
    required List<String> domains,
  }) async => domains;

  Map<String, int> answers = {'c1': 0, 'c1b': 1, 'c2': 2, 's1': 2};
  bool answersFail = false;
  final asked = <String>[];

  @override
  Future<AssessmentResults?> latestResults() async => AssessmentResults(
    assessmentId: 'a-1',
    childId: 'c-1',
    childName: 'Maya',
    childGender: ChildGender.girl,
    submittedAt: DateTime(2026, 12, 3, 12),
    domains: _domains,
  );

  @override
  Future<Map<String, int>> responses(String assessmentId) async {
    asked.add(assessmentId);
    if (answersFail) throw Exception('offline');
    return answers;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBank implements QuestionBankRepository {
  final asked = <(String, String?)>[];

  @override
  Future<EligibleQuestionSet> eligibleQuestions(
    String childId, {
    String? assessmentId,
  }) async {
    asked.add((childId, assessmentId));
    return _questions;
  }
}

class _NoPlan implements ActivityRepository {
  @override
  Future<int> completedThisWeek(String childId, String activityId) async =>
      throw UnimplementedError();

  @override
  Future<ActivityFeedback> saveFeedback(
    String sessionId, {
    String? difficulty,
    String? engagement,
  }) async => throw UnimplementedError();

  @override
  Future<ActivityCompletion> completeSession(
    String sessionId, {
    int? activeSeconds,
  }) async => throw UnimplementedError();

  @override
  Future<ActivitySession> startSession(
    String childId,
    String activityId, {
    String? recommendationId,
  }) async => throw UnimplementedError();

  @override
  Future<Activity?> byId(String id) async => null;

  @override
  Future<List<RecommendedActivity>> todaysPlan(
    String childId, {
    DateTime? day,
  }) async => const [];

  @override
  Future<List<Activity>> published() async => const [];
}

void main() {
  group('seenSkills', () {
    test('lists the answered steps of one domain, simpler steps marked', () {
      final seen = seenSkills(
        questions: _questions,
        answers: const {'c1': 0, 'c1b': 1, 'c2': 2, 's1': 2},
        domainCode: 'communication',
      );
      expect(seen.map((s) => s.questionId), ['c1', 'c1b', 'c2']);
      expect(seen.map((s) => s.answer), [
        'Not yet',
        'Sometimes',
        'Consistently',
      ]);
      expect(seen.map((s) => s.simplerStep), [false, true, false]);
    });

    test('a step that was never reached is left out, not guessed', () {
      final seen = seenSkills(
        questions: _questions,
        answers: const {'c1': 2, 'c2': 1},
        domainCode: 'communication',
      );
      expect(seen.map((s) => s.questionId), ['c1', 'c2']);
    });
  });

  group('DomainDetailPage', () {
    late _FakeAssessments assessments;
    late _FakeBank bank;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1206, 2622);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            assessmentRepositoryProvider.overrideWithValue(assessments),
            questionBankRepositoryProvider.overrideWithValue(bank),
            activityRepositoryProvider.overrideWithValue(_NoPlan()),
          ],
          child: MaterialApp.router(
            routerConfig: GoRouter(
              routes: [
                GoRoute(path: '/', builder: (_, _) => const ResultsPage()),
                GoRoute(
                  path: AppRoutes.home,
                  builder: (_, _) => const Text('Home'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      assessments = _FakeAssessments();
      bank = _FakeBank();
    });

    testWidgets('FT-059 a11y probe', (tester) async {
      mockDeviceStorage();
      await open(tester);
      await tester.pumpAndSettle();
      await expectAccessible(tester);
    });
    testWidgets('a focus area opens with its stage, chip and answers', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Communication'));
      await tester.pumpAndSettle();

      expect(find.text("Maya's results"), findsOneWidget);
      expect(find.text('Focus area 1'), findsOneWidget);
      expect(find.text('communication summary.'), findsOneWidget);
      expect(find.text('Does Maya say 10 to 20 words?'), findsOneWidget);
      expect(find.text('Does Maya respond to her name?'), findsOneWidget);
      expect(find.text('Simpler step, asked after Not yet'), findsOneWidget);
      expect(find.text('Not yet'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('guidance-domain.talk_to_professional')),
        findsOneWidget,
      );
      // Only this check-in and child.
      expect(bank.asked, [('c-1', 'a-1')]);
      expect(assessments.asked, ['a-1']);
    });

    testWidgets('a strength opens too, without a focus chip', (tester) async {
      await open(tester);
      await tester.scrollUntilVisible(find.text('Sensory'), 200);
      await tester.tap(find.text('Sensory'));
      await tester.pumpAndSettle();
      expect(find.text('Does Maya cope with loud noises?'), findsOneWidget);
      expect(find.textContaining('Focus area'), findsNothing);
      expect(find.textContaining('another professional'), findsNothing);
    });

    testWidgets('back returns to the results as they were left', (
      tester,
    ) async {
      await open(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ResultsPage)),
      );
      // Swap with the screen reader action, then open and come back.
      final semantics = tester.ensureSemantics();
      final row = find.bySemanticsLabel(RegExp('^Fine Motor'));
      final node = tester.getSemantics(row);
      final swap = node.getSemanticsData().customSemanticsActionIds!.first;
      tester.binding.pipelineOwner.semanticsOwner!.performAction(
        node.id,
        SemanticsAction.customAction,
        swap,
      );
      await tester.pumpAndSettle();
      semantics.dispose();

      await tester.tap(find.text('Fine Motor'));
      await tester.pumpAndSettle();
      expect(find.text('Focus area 1'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel("Back to Maya's results"));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Build the plan'));
      await tester.pumpAndSettle();
      expect(container.read(chosenFocusAreasProvider), [
        'fine_motor',
        'cognitive',
        'daily_living',
      ]);
    });

    testWidgets('answers that fail to load can be retried', (tester) async {
      assessments.answersFail = true;
      await open(tester);
      await tester.tap(find.text('Cognitive'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load your answers"), findsOneWidget);

      assessments.answersFail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      // Cognitive has no answered questions in this bank: a plain note,
      // nothing made up.
      expect(
        find.text("The answers for this area aren't available."),
        findsOneWidget,
      );
    });
  });
}
