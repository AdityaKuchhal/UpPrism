// FT-041: the home screen.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/core/network/connectivity.dart';
import 'package:upprism/features/activities/data/activity_repository.dart';
import 'package:upprism/features/dashboard/data/dashboard_repository.dart';
import 'package:upprism/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';

import '../../helpers/a11y.dart';

final _today = DateUtils.dateOnly(DateTime.now());
String _d(DateTime d) => d.toIso8601String().substring(0, 10);

Map<String, dynamic> _activity(int slot, String title, {bool done = false}) => {
  'recommendation_id': 'r-$slot',
  'activity_id': 'a-$slot',
  'activity_key': 'k-$slot',
  'title': title,
  'domain_code': slot == 1 ? 'communication' : 'cognitive',
  'reason_code': 'priority_domain',
  'slot': slot,
  'duration_minutes': 10,
  'difficulty': 'easy',
  'done': done,
};

Map<String, dynamic> _payload({bool planned = true}) {
  final monday = _today.subtract(Duration(days: _today.weekday - 1));
  final activities = planned
      ? [
          _activity(1, 'Story time together'),
          _activity(2, 'Find the pair', done: true),
          _activity(3, 'Animal names'),
        ]
      : <Map<String, dynamic>>[];
  return {
    'child': {'id': 'c-1', 'name': 'Maya', 'gender': 'girl', 'age_months': 32},
    'focus_areas': [
      {'domain_code': 'communication', 'rank': 1, 'display_level': 'Emerging'},
      {'domain_code': 'cognitive', 'rank': 2, 'display_level': 'Emerging'},
      {'domain_code': 'daily_living', 'rank': 3, 'display_level': 'Building'},
    ],
    'today': {
      'date': _d(_today),
      'planned': planned,
      'activities': activities,
      'done': planned ? 1 : 0,
      'total': activities.length,
    },
    'week': [
      for (var i = 0; i < 7; i++)
        {'date': _d(monday.add(Duration(days: i))), 'completed': 0},
    ],
    'recent': [
      {
        'session_id': 's-1',
        'activity_id': 'a-9',
        'title': 'Tidy-up time',
        'domain_code': 'daily_living',
        'completed_at': _today
            .subtract(const Duration(days: 1))
            .add(const Duration(hours: 10))
            .toUtc()
            .toIso8601String(),
      },
    ],
    'stats': {'completed_this_week': 1, 'completed_total': 1},
  };
}

class _FakeDashboard implements DashboardRepository {
  Map<String, dynamic> reply = _payload();
  bool fails = false;
  int reads = 0;

  @override
  Future<DashboardHome> home(String childId, {DateTime? day}) async {
    reads++;
    if (fails) throw Exception('offline');
    return DashboardHome.fromJson(reply);
  }
}

class _FakePlan implements ActivityRepository {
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

  int made = 0;

  @override
  Future<List<RecommendedActivity>> todaysPlan(
    String childId, {
    DateTime? day,
  }) async {
    made++;
    return const [];
  }

  @override
  Future<List<Activity>> published() async => const [];
}

void main() {
  late _FakeDashboard repo;
  late _FakePlan plan;
  late StreamController<bool> online;

  setUp(() {
    repo = _FakeDashboard();
    plan = _FakePlan();
    online = StreamController<bool>.broadcast();
  });
  tearDown(() => online.close());

  Future<void> open(WidgetTester tester, {double textScale = 1}) async {
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(repo),
        activityRepositoryProvider.overrideWithValue(plan),
        parentFirstNameProvider.overrideWithValue('Priya'),
        onlineProvider.overrideWith((ref) => online.stream),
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
              routes: [
                GoRoute(path: '/', builder: (_, __) => const DashboardPage()),
                GoRoute(
                  path: '/activity/:id',
                  builder: (_, s) => Text('Activity ${s.pathParameters['id']}'),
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
  testWidgets('shows focus areas, Today\'s pick and the rest of today', (
    tester,
  ) async {
    await open(tester);
    expect(find.textContaining(', Priya'), findsOneWidget);
    expect(find.text('Focus areas'), findsOneWidget);
    expect(find.text('Communication'), findsWidgets);
    expect(find.text('Daily Living'), findsWidgets);
    expect(find.text('Building'), findsOneWidget);
    expect(find.text("Today's pick · Communication"), findsOneWidget);
    expect(find.text('Story time together'), findsOneWidget);
    expect(find.text('Also for today'), findsOneWidget);
    expect(find.text('1 of 3 done'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('Start opens the activity', (tester) async {
    await open(tester);
    await tester.tap(find.text('Start · 10 min'));
    await tester.pumpAndSettle();
    expect(find.text('Activity a-1'), findsOneWidget);
  });

  testWidgets('recent completions sit apart, with no progress wording', (
    tester,
  ) async {
    await open(tester);
    await tester.scrollUntilVisible(find.text('Recently done'), 200);
    expect(find.text('Tidy-up time'), findsOneWidget);
    expect(find.textContaining('Yesterday'), findsOneWidget);
    expect(
      find.textContaining(
        RegExp('progress|improv|diagnos|delay', caseSensitive: false),
      ),
      findsNothing,
    );
  });

  testWidgets('pull to refresh re-reads without making another plan', (
    tester,
  ) async {
    await open(tester);
    expect(repo.reads, 1);
    await tester.fling(find.text('Focus areas'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(repo.reads, 2);
    expect(plan.made, 0);
  });

  testWidgets('a failed first load shows Try again, which recovers', (
    tester,
  ) async {
    repo.fails = true;
    await open(tester);
    expect(find.text("Couldn't load today"), findsOneWidget);
    repo.fails = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Story time together'), findsOneWidget);
  });

  testWidgets('a failed refresh keeps what was loaded, with Retry', (
    tester,
  ) async {
    await open(tester);
    repo.fails = true;
    await tester.fling(find.text('Focus areas'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text("Couldn't refresh"), findsOneWidget);
    expect(find.text('Story time together'), findsOneWidget);
  });

  testWidgets('no network shows You\'re offline; reconnecting refreshes', (
    tester,
  ) async {
    await open(tester);
    online.add(true);
    await tester.pump();
    final before = repo.reads;
    online.add(false);
    await tester.pumpAndSettle();
    expect(find.text("You're offline"), findsOneWidget);
    expect(
      find.text('Saving and new plans need a connection.'),
      findsOneWidget,
    );
    expect(find.text('Story time together'), findsOneWidget);
    online.add(true);
    await tester.pumpAndSettle();
    expect(repo.reads, before + 1);
    expect(find.text("You're offline"), findsNothing);
  });

  testWidgets('no picks for today shows the empty state', (tester) async {
    repo.reply = _payload(planned: false);
    await open(tester);
    expect(plan.made, 1, reason: 'tried to make the plan once');
    expect(find.text("Today's activities aren't ready yet"), findsOneWidget);
  });

  testWidgets('large text lays out without overflow', (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await open(tester, textScale: 1.6);
    expect(tester.takeException(), isNull);
    expect(find.text('Story time together'), findsOneWidget);
    // Cards stack one per row so titles don't break mid-word.
    await tester.scrollUntilVisible(find.text('Animal names'), 200);
    final pair = tester.getTopLeft(find.text('Find the pair'));
    final animals = tester.getTopLeft(find.text('Animal names'));
    expect(animals.dx, pair.dx);
    expect(animals.dy, greaterThan(pair.dy));
  });
}
