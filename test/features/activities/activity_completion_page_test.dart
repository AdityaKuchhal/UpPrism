// FT-045: the done screen after Finish.
import 'package:flutter/material.dart';

import 'dart:ui' show Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/features/activities/data/activity_repository.dart';
import 'package:upprism/features/activities/presentation/pages/activity_completion_page.dart';
import 'package:upprism/features/dashboard/data/dashboard_repository.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';

import '../../helpers/a11y.dart';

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

Map<String, dynamic> _pick(int slot, String id, String title, bool done) => {
  'recommendation_id': 'r-$slot',
  'activity_id': id,
  'activity_key': 'k-$slot',
  'title': title,
  'domain_code': 'cognitive',
  'reason_code': 'priority_domain',
  'slot': slot,
  'duration_minutes': 10,
  'difficulty': 'easy',
  'done': done,
};

class _Dashboard implements DashboardRepository {
  // a-1 is the activity just finished; a-2 is done; a-3 is next.
  List<Map<String, dynamic>> picks = [
    _pick(1, 'a-1', 'Story time together', true),
    _pick(2, 'a-2', 'Animal names', true),
    _pick(3, 'a-3', 'Find the pair', false),
    _pick(4, 'a-4', 'Stack the cups', false),
  ];

  @override
  Future<DashboardHome> home(String childId, {DateTime? day}) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return DashboardHome.fromJson({
      'child': {
        'id': 'c-1',
        'name': 'Maya',
        'gender': 'girl',
        'age_months': 32,
      },
      'focus_areas': [
        {
          'domain_code': 'communication',
          'rank': 1,
          'display_level': 'Emerging',
        },
        {'domain_code': 'cognitive', 'rank': 2, 'display_level': 'Emerging'},
        {'domain_code': 'daily_living', 'rank': 3, 'display_level': 'Building'},
      ],
      'today': {
        'date': today,
        'planned': true,
        'activities': picks,
        'done': picks.where((p) => p['done'] == true).length,
        'total': picks.length,
      },
      'week': <Map<String, dynamic>>[],
      'recent': <Map<String, dynamic>>[],
      'stats': {'completed_this_week': 2, 'completed_total': 2},
    });
  }
}

void main() {
  late _Repo repo;
  late _Dashboard dashboard;
  setUp(() {
    repo = _Repo();
    dashboard = _Dashboard();
  });

  Future<void> open(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        activityRepositoryProvider.overrideWithValue(repo),
        dashboardRepositoryProvider.overrideWithValue(dashboard),
      ],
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
                  path: '/activity/:id',
                  builder: (_, s) =>
                      Text('Activity ${s.pathParameters['id']} ${s.uri.query}'),
                ),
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

  testWidgets('FT-059 a11y probe', (tester) async {
    mockDeviceStorage();
    await open(tester);
    await tester.pumpAndSettle();
    await expectAccessible(tester);
  });
  testWidgets('FT-059 a11y probe 2x', (tester) async {
    mockDeviceStorage();
    await open(tester, textScale: 2);
    await tester.pumpAndSettle();
    await expectAccessible(tester);
  });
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

  testWidgets('Next opens the next of today\'s picks not done yet', (
    tester,
  ) async {
    await open(tester);
    final next = find.text('Next: Find the pair');
    await tester.scrollUntilVisible(next, 100);
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Activity a-3 rec=r-3'), findsOneWidget);
  });

  testWidgets('with nothing left today only Back to home shows', (
    tester,
  ) async {
    dashboard.picks = [_pick(1, 'a-1', 'Story time together', true)];
    await open(tester);
    await tester.scrollUntilVisible(find.text('Back to home'), 100);
    expect(find.textContaining('Next:'), findsNothing);
  });
}
