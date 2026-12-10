// FT-031: results and focus areas in one screen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/core/router/app_routes.dart';

import 'package:upprism/features/assessment/data/assessment_repository.dart';
import 'package:upprism/features/assessment/domain/results_sections.dart';
import 'package:upprism/features/assessment/presentation/pages/results_page.dart';

/// Stage from the v2 bands: 0-40 Emerging, 41-70 Building, 71+ Consistent.
DomainResult _r(String code, double pct) => DomainResult(
  domainCode: code,
  rawScore: pct / 10,
  maxScore: 10,
  percentage: pct,
  displayLevel: pct <= 40
      ? 'Emerging'
      : pct <= 70
      ? 'Building'
      : 'Consistent',
  explanation: 'Some of these skills are showing up.',
);

// Emerging: communication 20, cognitive 30, daily living 40.
// Building: attention 50, fine motor 60. Consistent: social, sensory, gross.
final _mixed = [
  _r('gross_motor', 100),
  _r('fine_motor', 60),
  _r('daily_living', 40),
  _r('sensory', 90),
  _r('attention_play', 50),
  _r('cognitive', 30),
  _r('social_emotional', 80),
  _r('communication', 20),
];

const _all = [
  'communication',
  'cognitive',
  'sensory',
  'fine_motor',
  'gross_motor',
  'daily_living',
  'attention_play',
  'social_emotional',
];

List<String> _codes(List<DomainResult> rs) => [
  for (final r in rs) r.domainCode,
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
      childId: 'c-1',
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
    test(
      'Emerging is focus, Building still building, Consistent strengths',
      () {
        final s = ResultsSections.suggested(_mixed);
        expect(_codes(s.focus), ['communication', 'cognitive', 'daily_living']);
        expect(_codes(s.stillBuilding), ['attention_play', 'fine_motor']);
        expect(_codes(s.strengths), [
          'social_emotional',
          'sensory',
          'gross_motor',
        ]);
        expect(s.canBuildPlan, isTrue);
      },
    );

    test('40 is Emerging, 41 Building, 71 Consistent', () {
      final s = ResultsSections.suggested([
        _r('communication', 40),
        _r('cognitive', 40),
        _r('sensory', 40),
        _r('fine_motor', 41),
        _r('gross_motor', 70),
        _r('daily_living', 71),
        _r('attention_play', 100),
        _r('social_emotional', 100),
      ]);
      expect(_codes(s.focus), ['sensory', 'cognitive', 'communication']);
      expect(_codes(s.stillBuilding), ['fine_motor', 'gross_motor']);
      expect(_codes(s.strengths), [
        'daily_living',
        'attention_play',
        'social_emotional',
      ]);
    });

    test('at most three focus areas: extra Emerging is still building', () {
      final s = ResultsSections.suggested([
        _r('communication', 10),
        _r('cognitive', 20),
        _r('sensory', 30),
        _r('fine_motor', 40),
        for (final c in _all.skip(4)) _r(c, 90),
      ]);
      expect(_codes(s.focus), ['communication', 'cognitive', 'sensory']);
      expect(_codes(s.stillBuilding), ['fine_motor']);
      expect(s.strengths, hasLength(4));
      expect(s.canBuildPlan, isTrue);
    });

    test('fewer than three Emerging: the weakest of the rest fill focus', () {
      final s = ResultsSections.suggested([
        _r('gross_motor', 30),
        _r('fine_motor', 60),
        _r('communication', 90),
        for (final c in [
          'daily_living',
          'sensory',
          'attention_play',
          'cognitive',
          'social_emotional',
        ])
          _r(c, 100),
      ]);
      expect(_codes(s.focus), ['gross_motor', 'fine_motor', 'communication']);
      expect(s.stillBuilding, isEmpty);
      expect(s.strengths, hasLength(5));
    });

    test('ties keep questionnaire order, so the suggestion is stable', () {
      final s = ResultsSections.suggested([for (final c in _all) _r(c, 50)]);
      expect(_codes(s.focus), ['fine_motor', 'gross_motor', 'daily_living']);
    });

    test('swap trades a focus area with a still-building domain only', () {
      final s = ResultsSections.suggested(_mixed);
      final swapped = s.swap(2, 'fine_motor');
      expect(_codes(swapped.focus), [
        'communication',
        'cognitive',
        'fine_motor',
      ]);
      expect(_codes(swapped.stillBuilding), ['daily_living', 'attention_play']);
      // Strengths never move in.
      expect(identical(s.swap(0, 'sensory'), s), isTrue);
    });

    test('Building fills focus before Consistent', () {
      final s = ResultsSections.suggested([
        _r('gross_motor', 30),
        _r('fine_motor', 35),
        _r('communication', 75),
        _r('cognitive', 60),
        for (final c in [
          'daily_living',
          'sensory',
          'attention_play',
          'social_emotional',
        ])
          _r(c, 100),
      ]);
      expect(_codes(s.focus), ['gross_motor', 'fine_motor', 'cognitive']);
      expect(s.stillBuilding, isEmpty);
      expect(_codes(s.strengths).first, 'communication');
    });
  });

  group('ResultsPage', () {
    late _FakeResults repo;

    Future<ProviderContainer> open(WidgetTester tester) async {
      final container = ProviderContainer(
        overrides: [assessmentRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: GoRouter(
              routes: [
                GoRoute(path: '/', builder: (_, __) => const ResultsPage()),
                GoRoute(
                  path: AppRoutes.home,
                  builder: (_, __) => const Text('Home'),
                ),
              ],
            ),
          ),
        ),
      );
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
      expect(
        find.text(
          "A snapshot of what you've seen at home, not a "
          'diagnosis.',
        ),
        findsOneWidget,
      );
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

    testWidgets(
      'dragging a still-building domain onto a focus area swaps them',
      (tester) async {
        tester.view.physicalSize = const Size(1206, 2622);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final container = await open(tester);
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
        await tester.pumpAndSettle();
        final from = tester.getCenter(find.text('Fine Motor'));
        final to = tester.getCenter(find.text('Daily Living'));
        final gesture = await tester.startGesture(from);
        await tester.pump(const Duration(milliseconds: 400));
        for (var i = 1; i <= 10; i++) {
          await gesture.moveTo(Offset.lerp(from, to, i / 10)!);
          await tester.pump(const Duration(milliseconds: 16));
        }
        // The faded original and the dragged copy.
        expect(find.text('Fine Motor'), findsNWidgets(2));
        expect(tester.getCenter(find.text('Daily Living')), to);
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Build the plan'));
        await tester.pumpAndSettle();
        expect(container.read(chosenFocusAreasProvider), [
          'communication',
          'cognitive',
          'fine_motor',
        ]);
      },
    );

    testWidgets('Build the plan keeps the three focus areas', (tester) async {
      final container = await open(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Build the plan'));
      await tester.pumpAndSettle();
      expect(container.read(chosenFocusAreasProvider), [
        'communication',
        'cognitive',
        'daily_living',
      ]);
    });
  });
}
