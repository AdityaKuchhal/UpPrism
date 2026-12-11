// FT-045: the done screen after Finish.
import 'package:flutter/material.dart';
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
  Future<ActivityCompletion> completeSession(String sessionId) async =>
      throw UnimplementedError();
  @override
  Future<ActivitySession> startSession(
    String childId,
    String activityId, {
    String? recommendationId,
  }) async => throw UnimplementedError();
}

void main() {
  Future<void> open(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [activityRepositoryProvider.overrideWithValue(_Repo())],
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
    expect(
      find.textContaining(RegExp(r'%|progress|score', caseSensitive: false)),
      findsNothing,
    );
  });

  testWidgets('Back to home goes home', (tester) async {
    await open(tester);
    await tester.tap(find.text('Back to home'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('large text lays out without overflow', (tester) async {
    await open(tester, textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
