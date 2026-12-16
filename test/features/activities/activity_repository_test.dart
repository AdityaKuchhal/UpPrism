// FT-035: published activities as the app reads them.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/features/activities/data/activity_repository.dart';

Map<String, dynamic> _row({
  Object? materials = const ['Blocks', 'A bowl'],
  Object? steps = const ['First.', 'Second.', 'Third.'],
  String? safety,
  Object? tips,
}) => {
  'id': 'a-1',
  'activity_key': 'colour_sort',
  'version': 2,
  'title': 'Colour sort',
  'domain_code': 'cognitive',
  'target_skill': 'Sorting and matching',
  'age_min_months': 24,
  'age_max_months': 59,
  'difficulty': 'easy',
  'duration_minutes': 10,
  'materials': materials,
  'steps': steps,
  'benefits': 'Noticing what is the same.',
  'safety_notes': safety,
  'step_tips': tips,
};

class _FakeActivities implements ActivityRepository {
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

  int loads = 0;

  @override
  Future<List<RecommendedActivity>> todaysPlan(
    String childId, {
    DateTime? day,
  }) async => const [];

  @override
  Future<List<Activity>> published() async {
    loads++;
    return [Activity.fromRow(_row())];
  }
}

void main() {
  test('materials and steps keep their order', () {
    final a = Activity.fromRow(_row());
    expect(a.key, 'colour_sort');
    expect(a.version, 2);
    expect(a.materials, ['Blocks', 'A bowl']);
    expect(a.steps, ['First.', 'Second.', 'Third.']);
    expect(a.safetyNotes, isNull);
    expect(() => a.steps.add('Fourth.'), throwsUnsupportedError);
  });

  test('no materials is fine; blank safety notes count as none', () {
    final a = Activity.fromRow(_row(materials: const [], safety: '  '));
    expect(a.materials, isEmpty);
    expect(a.safetyNotes, isNull);
    expect(
      Activity.fromRow(_row(safety: 'Stay close.')).safetyNotes,
      'Stay close.',
    );
  });

  test('step tips line up with the steps; blanks are steps without one', () {
    final a = Activity.fromRow(
      _row(tips: const ['Go slowly.', ' ', 'Praise it.']),
    );
    expect(a.tipFor(0), 'Go slowly.');
    expect(a.tipFor(1), isNull);
    expect(a.tipFor(2), 'Praise it.');
  });

  test(
    'missing or mismatched tips are ignored, never shown on the wrong step',
    () {
      expect(Activity.fromRow(_row()).stepTips, isEmpty);
      expect(
        Activity.fromRow(_row(tips: const ['Only one.'])).tipFor(0),
        isNull,
      );
    },
  );

  test('malformed content is refused, not shown half-right', () {
    expect(
      () => Activity.fromRow(_row(steps: const [])),
      throwsFormatException,
    );
    expect(
      () => Activity.fromRow(_row(steps: 'Do it.')),
      throwsFormatException,
    );
    expect(
      () => Activity.fromRow(_row(materials: const ['Cup', 3])),
      throwsFormatException,
    );
    expect(
      () => Activity.fromRow(_row(steps: const ['One.', ' '])),
      throwsFormatException,
    );
  });

  test('age window is inclusive at both ends', () {
    final a = Activity.fromRow(_row());
    expect(a.fitsAge(23), isFalse);
    expect(a.fitsAge(24), isTrue);
    expect(a.fitsAge(59), isTrue);
    expect(a.fitsAge(60), isFalse);
  });

  test('the published library loads through the repository', () async {
    final fake = _FakeActivities();
    final container = ProviderContainer(
      overrides: [activityRepositoryProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);
    final list = await container.read(publishedActivitiesProvider.future);
    expect(list.single.title, 'Colour sort');
    await container.read(publishedActivitiesProvider.future);
    expect(fake.loads, 1);
  });

  test('a day\'s pick reads from the server row', () {
    final r = RecommendedActivity.fromRow({
      'recommendation_id': 'r-1',
      'activity_id': 'a-1',
      'activity_key': 'ball_roll_turns_0001',
      'title': 'Ball Roll Turns',
      'domain_code': 'attention_play',
      'reason_code': 'priority_domain',
      'slot': 1,
      'duration_minutes': 5,
    });
    expect(r.isTodaysPick, isTrue);
    expect(r.domainCode, 'attention_play');
    expect(r.durationMinutes, 5);
  });
}
