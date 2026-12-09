// FT-031: results and focus areas in one screen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/core/router/app_routes.dart';

import 'package:upprism/features/assessment/data/assessment_repository.dart';
import 'package:upprism/features/assessment/domain/results_sections.dart';
import 'package:upprism/features/assessment/presentation/pages/results_page.dart';

DomainResult _r(String code, double pct, [String level = 'Building']) =>
    DomainResult(
      domainCode: code,
      rawScore: pct / 10,
      maxScore: 10,
      percentage: pct,
      displayLevel: level,
      explanation: 'Some of these skills are showing up.',
    );

// Weakest first: communication 20, cognitive 30, daily living 40,
// attention 50, fine motor 60; strengths sensory, social, gross.
final _mixed = [
  _r('gross_motor', 100, 'Consistent'),
  _r('fine_motor', 60),
  _r('daily_living', 40),
  _r('sensory', 90, 'Consistent'),
  _r('attention_play', 50),
  _r('cognitive', 30, 'Emerging'),
  _r('social_emotional', 80, 'Consistent'),
  _r('communication', 20, 'Emerging'),
];

class _FakeResults implements AssessmentRepository {
  List<DomainResult>? domains;
  bool fails = false;
  int loads = 0;

  @override
  Future<AssessmentResults?> latestResults() async {
    loads++;
    if (fails) throw Exception('offline');
    final d = domains;
    if (d == null) return null;
    return AssessmentResults(
      assessmentId: 'a-1',
      childName: 'Maya',
      submittedAt: DateTime(2026, 12, 3, 12),
      domains: d,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('ResultsSections', () {
    test('focus is the three weakest, strengths are 80% and up', () {
      final s = ResultsSections.suggested(_mixed);
      expect(s.focus.map((r) => r.domainCode),
          ['communication', 'cognitive', 'daily_living']);
      expect(s.stillBuilding.map((r) => r.domainCode),
          ['attention_play', 'fine_motor']);
      expect(s.strengths.map((r) => r.domainCode),
          ['social_emotional', 'sensory', 'gross_motor']);
      expect(s.canBuildPlan, isTrue);
    });

    test('ties keep questionnaire order, so the suggestion is stable', () {
      final s = ResultsSections.suggested([
        for (final c in [
          'communication', 'cognitive', 'sensory', 'fine_motor',
          'gross_motor', 'daily_living', 'attention_play', 'social_emotional',
        ])
          _r(c, 50),
      ]);
      expect(s.focus.map((r) => r.domainCode),
          ['fine_motor', 'gross_motor', 'daily_living']);
    });

    test('a weak strength-level domain still fills focus', () {
      // Only two domains under 80%: the third focus area is the weakest
      // of the rest, and Still building is empty.
      final s = ResultsSections.suggested([
        _r('gross_motor', 30, 'Emerging'),
        _r('fine_motor', 40),
        for (final c in [
          'daily_living', 'sensory', 'attention_play', 'cognitive',
          'social_emotional',
        ])
          _r(c, 100, 'Consistent'),
        _r('communication', 90, 'Consistent'),
      ]);
      expect(s.focus.map((r) => r.domainCode),
          ['gross_motor', 'fine_motor', 'communication']);
      expect(s.stillBuilding, isEmpty);
      expect(s.strengths, hasLength(5));
    });

    test('swap trades a focus area with a still-building domain only', () {
      final s = ResultsSections.suggested(_mixed);
      final swapped = s.swap(2, 'fine_motor');
      expect(swapped.focus.map((r) => r.domainCode),
          ['communication', 'cognitive', 'fine_motor']);
      expect(swapped.stillBuilding.map((r) => r.domainCode),
          ['daily_living', 'attention_play']);
      expect(swapped.focus, hasLength(3));
      // Strengths never move.
      expect(identical(s.swap(0, 'sensory'), s), isTrue);
    });
  });

  group('ResultsPage', () {
    late _FakeResults repo;

    Future<ProviderContainer> open(WidgetTester tester) async {
      final container = ProviderContainer(overrides: [
        assessmentRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, __) => const ResultsPage()),
            GoRoute(
              path: AppRoutes.home,
              builder: (_, __) => const Text('Home'),
            ),
          ]),
        ),
      ));
      return container;
    }

    setUp(() => repo = _FakeResults()..domains = _mixed);

    testWidgets('shows the three sections in plain language', (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      expect(find.text("Maya's results"), findsOneWidget);
      expect(find.text('Questionnaire · 3 December 2026'), findsOneWidget);
      expect(find.text('Domains to focus on'), findsOneWidget);
      expect(find.text('3 of 3'), findsOneWidget);
      expect(find.text('Still building'), findsOneWidget);
      expect(find.text('Strengths'), findsOneWidget);
      expect(find.text("A snapshot of what you've seen at home, not a "
          'diagnosis.'), findsOneWidget);
      expect(find.text('Communication'), findsOneWidget);
    });

    testWidgets('a failed load retries without resubmitting', (tester) async {
      repo.fails = true;
      await open(tester);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load the results"), findsOneWidget);
      repo.fails = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(repo.loads, 2);
      expect(find.text("Maya's results"), findsOneWidget);
    });

    testWidgets('Build the plan keeps the three focus areas', (tester) async {
      final container = await open(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Build the plan'));
      await tester.pumpAndSettle();
      expect(container.read(chosenFocusAreasProvider),
          ['communication', 'cognitive', 'daily_living']);
    });
  });
}
