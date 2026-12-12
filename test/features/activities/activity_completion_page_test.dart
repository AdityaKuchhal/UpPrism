// FT-045: the done screen after Finish.
import 'package:flutter/material.dart';

import 'dart:ui' show Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/features/activities/data/activity_repository.dart';
import 'package:upprism/features/activities/presentation/pages/activity_completion_page.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';

const _story = Activity(
  id: 'a-1',
  key: 'k',
  version: 1,
  title: 'Story time together',
  domainCode: 'communication',
  targetSkill: 'Joining two words',
  ageMinMonths: 24,
  ageMaxMonths: 35,
  difficulty: 'easy',
  durationMinutes: 10,
  materials: [],
  steps: ['Read'],
  benefits: 'Hearing a word, then saying it.',
);

class _Repo implements ActivityRepository {
  final saves = <(String, String?, String?)>[];
  bool fails = false;

  int weekCount = 2;

  @override
  Future<int> completedThisWeek(String childId, String activityId) async =>
      weekCount;

  @override
  Future<ActivityFeedback> saveFeedback(
    String sessionId, {
    String? difficulty,
    String? engagement,
  }) async {
    saves.add((sessionId, difficulty, engagement));
    if (fails) throw Exception('offline');
    return ActivityFeedback(difficulty: difficulty, engagement: engagement);
  }

  @override
  Future<Activity?> byId(String id) async => _story;
  @override
  Future<List<Activity>> published() async => const [];
  @override
  Future<List<RecommendedActivity>> todaysPlan(
    String childId, {
    DateTime? day,
  }) async => const [];
  @override
  Future<ActivityCompletion> completeSession(
    String sessionId, {
    int? activeSeconds,
  }) async =>
      throw UnimplementedError();
  @override
  Future<ActivitySession> startSession(
    String childId,
    String activityId, {
    String? recommendationId,
  }) async => throw UnimplementedError();
}

void main() {
  late _Repo repo;
  setUp(() => repo = _Repo());

  Future<void> open(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [activityRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container
        .read(childNotifierProvider.notifier)
        .setChild(
          ChildModel(
            id: 'c-1',
            parentId: 'p-1',
            name: 'Maya',
            dateOfBirth: DateTime(2024, 4, 1),
            gender: 'girl',
            ageGroup: '2-3',
            createdAt: DateTime(2026, 12, 1),
            updatedAt: DateTime(2026, 12, 1),
          ),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: MaterialApp.router(
            routerConfig: GoRouter(
              initialLocation: '/done',
              routes: [
                GoRoute(path: '/home', builder: (_, __) => const Text('Home')),
                GoRoute(
                  path: '/done',
                  builder: (_, __) => const ActivityCompletionPage(
                    activityId: 'a-1',
                    sessionId: 's-1',
                    duration: Duration(minutes: 9, seconds: 10),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('says what was done and for how long, with no scores', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Story time together, done'), findsOneWidget);
    expect(find.text('Nice work with Maya today.'), findsOneWidget);
    expect(find.text('Joining two words'), findsOneWidget);
    expect(find.text('9 min'), findsOneWidget);
    expect(find.text('1 of 1 step'), findsOneWidget);
    expect(find.text('2 this week'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'%|progress|score', caseSensitive: false)),
      findsNothing,
    );
  });

  testWidgets('Back to home goes home', (tester) async {
    await open(tester);
    await tester.scrollUntilVisible(find.text('Back to home'), 100);
    await tester.ensureVisible(find.text('Back to home'));
    await tester.tap(find.text('Back to home'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('large text lays out without overflow', (tester) async {
    await open(tester, textScale: 2);
    expect(tester.takeException(), isNull);
  });

  bool chosen(WidgetTester tester, String label) =>
      tester
          .getSemantics(find.bySemanticsLabel(label))
          .flagsCollection
          .isSelected ==
      Tristate.isTrue;

  testWidgets('each answer saves as it is tapped and can change', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('How did it feel for Maya?'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('How into it was she?'), 100);
    expect(find.text('How into it was she?'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Just right'), 100);
    await tester.ensureVisible(find.text('Just right'));
    await tester.tap(find.text('Just right'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Loved it'), 100);
    await tester.ensureVisible(find.text('Loved it'));
    await tester.tap(find.text('Loved it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Too hard'));
    await tester.pumpAndSettle();
    expect(repo.saves, [
      ('s-1', 'just_right', null),
      ('s-1', null, 'high'),
      ('s-1', 'too_difficult', null),
    ]);
    expect(chosen(tester, 'Too hard'), isTrue);
    expect(chosen(tester, 'Just right'), isFalse);
    expect(chosen(tester, 'Loved it'), isTrue);
    await tester.scrollUntilVisible(
      find.text(
        'Optional. Answers save as you tap and help shape what comes next.',
      ),
      100,
    );
  });

  testWidgets('a failed save puts the answer back and says so', (tester) async {
    await open(tester);
    repo.fails = true;
    await tester.tap(find.text('Too easy'));
    await tester.pumpAndSettle();
    expect(repo.saves, [('s-1', 'too_easy', null)]);
    expect(
      find.text("Couldn't save your answer. Please try again."),
      findsOneWidget,
    );
    expect(chosen(tester, 'Too easy'), isFalse);
  });
}
