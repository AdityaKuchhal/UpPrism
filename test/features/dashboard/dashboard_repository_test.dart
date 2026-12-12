// FT-040: the dashboard read model.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/features/activities/data/activity_repository.dart';
import 'package:upprism/features/dashboard/data/dashboard_repository.dart';

Map<String, dynamic> _payload({
  List<Map<String, dynamic>> activities = const [],
  List<Map<String, dynamic>> recent = const [],
  int focusCount = 3,
}) => {
  'child': {'id': 'c-1', 'name': 'Maya', 'gender': 'girl', 'age_months': 32},
  'focus_areas': [
    for (var i = 0; i < focusCount; i++)
      {
        'domain_code': ['communication', 'cognitive', 'daily_living'][i],
        'rank': i + 1,
        'display_level': i == 2 ? 'Building' : 'Emerging',
      },
  ],
  'today': {
    'date': '2026-12-03',
    'planned': activities.isNotEmpty,
    'activities': activities,
    'done': activities.where((a) => a['done'] == true).length,
    'total': activities.length,
  },
  'week': [
    for (var d = 1; d <= 7; d++)
      {'date': '2026-12-0$d', 'completed': d == 2 ? 1 : 0},
  ],
  'recent': recent,
  'stats': {'completed_this_week': 1, 'completed_total': 4},
};

Map<String, dynamic> _activity(int slot, {bool done = false}) => {
  'recommendation_id': 'r-$slot',
  'activity_id': 'a-$slot',
  'activity_key': 'k-$slot',
  'title': 'Activity $slot',
  'domain_code': 'communication',
  'reason_code': 'priority_domain',
  'slot': slot,
  'duration_minutes': 10,
  'difficulty': 'easy',
  'done': done,
};

class _FakeDashboard implements DashboardRepository {
  final List<Map<String, dynamic>> replies;
  int reads = 0;
  _FakeDashboard(this.replies);

  @override
  Future<DashboardHome> home(String childId, {DateTime? day}) async =>
      DashboardHome.fromJson(replies[(reads++).clamp(0, replies.length - 1)]);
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
  }) async =>
      throw UnimplementedError();

  @override
  Future<ActivitySession> startSession(
    String childId,
    String activityId, {
    String? recommendationId,
  }) async => throw UnimplementedError();

  @override
  Future<Activity?> byId(String id) async => null;

  final asked = <String>[];

  @override
  Future<List<RecommendedActivity>> todaysPlan(
    String childId, {
    DateTime? day,
  }) async {
    asked.add(childId);
    return const [];
  }

  @override
  Future<List<Activity>> published() async => const [];
}

void main() {
  test('reads the payload, picks in slot order', () {
    final home = DashboardHome.fromJson(
      _payload(
        activities: [_activity(3), _activity(1, done: true), _activity(2)],
        recent: [
          {
            'session_id': 's-1',
            'activity_id': 'a-1',
            'title': 'Activity 1',
            'domain_code': 'communication',
            'completed_at': '2026-12-03T14:00:00+00:00',
          },
        ],
      ),
    );
    expect(home.childName, 'Maya');
    expect(home.focusAreas.map((f) => f.domainCode), [
      'communication',
      'cognitive',
      'daily_living',
    ]);
    expect(home.focusAreas.last.displayLevel, 'Building');
    expect(home.today.map((a) => a.slot), [1, 2, 3]);
    expect(home.todaysPick?.title, 'Activity 1');
    expect(home.todaysPick?.done, isTrue);
    expect(home.doneToday, 1);
    expect(home.week, hasLength(7));
    expect(home.week[1].$2, 1);
    expect(home.recent.single.title, 'Activity 1');
    expect(home.completedTotal, 4);
  });

  test('empty states are empty lists, not nulls', () {
    final home = DashboardHome.fromJson(_payload());
    expect(home.planned, isFalse);
    expect(home.today, isEmpty);
    expect(home.todaysPick, isNull);
    expect(home.recent, isEmpty);
    expect(home.doneToday, 0);
  });

  test('an unplanned day gets its plan made, then is read again', () async {
    final repo = _FakeDashboard([
      _payload(),
      _payload(activities: [_activity(1), _activity(2)]),
    ]);
    final plan = _FakePlan();
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(repo),
        activityRepositoryProvider.overrideWithValue(plan),
      ],
    );
    addTearDown(container.dispose);
    final home = await container.read(dashboardHomeProvider('c-1').future);
    expect(plan.asked, ['c-1']);
    expect(repo.reads, 2);
    expect(home.today, hasLength(2));
  });

  test('a planned day is read once, no new plan', () async {
    final repo = _FakeDashboard([
      _payload(activities: [_activity(1)]),
    ]);
    final plan = _FakePlan();
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(repo),
        activityRepositoryProvider.overrideWithValue(plan),
      ],
    );
    addTearDown(container.dispose);
    await container.read(dashboardHomeProvider('c-1').future);
    expect(plan.asked, isEmpty);
    expect(repo.reads, 1);
  });

  test('no plan is made before the focus areas are chosen', () async {
    final repo = _FakeDashboard([_payload(focusCount: 0)]);
    final plan = _FakePlan();
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(repo),
        activityRepositoryProvider.overrideWithValue(plan),
      ],
    );
    addTearDown(container.dispose);
    final home = await container.read(dashboardHomeProvider('c-1').future);
    expect(plan.asked, isEmpty);
    expect(home.planned, isFalse);
  });
}
