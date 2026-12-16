// FT-044: the guided activity screen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/features/activities/data/activity_repository.dart';
import 'package:upprism/features/activities/presentation/pages/activity_session_page.dart';

import '../../helpers/a11y.dart';

const _story = Activity(
  id: 'a-1',
  key: 'k',
  version: 1,
  title: 'Story time together',
  domainCode: 'communication',
  targetSkill: 'Names familiar pictures',
  ageMinMonths: 24,
  ageMaxMonths: 35,
  difficulty: 'easy',
  durationMinutes: 10,
  materials: ['A picture book'],
  steps: [
    'Get comfy — sit close with the book',
    'Name and point — point to a picture and say its name',
    'Let them turn the page',
  ],
  benefits: 'Helps.',
  stepTips: ['Settle in first so they can see every page.', null, null],
);

class _Repo implements ActivityRepository {
  final completes = <String>[];
  final sentSeconds = <int?>[];
  Object? completeError;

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
  }) async {
    completes.add(sessionId);
    sentSeconds.add(activeSeconds);
    if (completeError != null) throw completeError!;
    return ActivityCompletion(
      sessionId: sessionId,
      activityId: 'a-1',
      completedAt: DateTime(2026, 12, 11),
      duration: const Duration(minutes: 9),
      alreadyCompleted: false,
    );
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
  Future<ActivitySession> startSession(
    String childId,
    String activityId, {
    String? recommendationId,
  }) async => throw UnimplementedError();
}

void main() {
  late _Repo repo;
  setUp(() => repo = _Repo());

  Future<void> open(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    double textScale = 1,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // Opened hours ago and left: only time on the steps counts.
    final started = DateTime.now().subtract(const Duration(hours: 3));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [activityRepositoryProvider.overrideWithValue(repo)],
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: MaterialApp.router(
            routerConfig: GoRouter(
              initialLocation: '/activity/a-1',
              routes: [
                GoRoute(
                  path: '/activity/:id',
                  builder: (_, __) => const Text('Detail'),
                  routes: [
                    GoRoute(
                      path: 'session/:sid',
                      builder: (_, s) => ActivitySessionPage(
                        activityId: 'a-1',
                        sessionId: s.pathParameters['sid']!,
                        startedAt: started,
                      ),
                    ),
                    GoRoute(
                      path: 'completion',
                      builder: (_, s) => Text(
                        'Completion ${s.uri.queryParameters['session']} '
                        '${s.uri.queryParameters['secs']}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.text('Detail')))
        .push('/activity/a-1/session/s-1');
    // Activity, then the saved step, then the push transition.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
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
  testWidgets('walks the steps in order with Back and Next', (tester) async {
    await open(tester);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('Get comfy'), findsOneWidget);
    expect(find.text('Sit close with the book'), findsOneWidget);
    expect(find.text('0:00'), findsOneWidget, reason: 'no step time yet');

    await tester.tap(find.text('Next step'));
    await tester.pump();
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('Name and point'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Previous step'));
    await tester.pump();
    expect(find.text('Step 1 of 3'), findsOneWidget);
  });

  testWidgets("a step's tip shows under it; a step without one shows none", (
    tester,
  ) async {
    await open(tester);
    expect(
      find.text('Settle in first so they can see every page.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Next step'));
    await tester.pump();
    expect(find.byKey(const ValueKey('step-tip')), findsNothing);
  });

  testWidgets('Finish shows only on the last step', (tester) async {
    await open(tester);
    expect(find.text('Finish activity'), findsNothing);
    await tester.tap(find.text('Next step'));
    await tester.pump();
    await tester.tap(find.text('Next step'));
    await tester.pump();
    expect(find.text('Next step'), findsNothing);
    expect(find.text('Let them turn the page'), findsOneWidget);
    await tester.tap(find.text('Finish activity'));
    await tester.pumpAndSettle();
    expect(repo.completes, ['s-1']);
    expect(find.text('Completion s-1 540'), findsOneWidget);
    expect(await SessionStepStore.read('s-1'), 0, reason: 'step cleared');
  });

  testWidgets('a failed Finish keeps the session open with Try again', (
    tester,
  ) async {
    repo.completeError = Exception('offline');
    await open(tester, prefs: {'activity_session_step_s-1': 2});
    await tester.tap(find.text('Finish activity'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("Couldn't save. Check your connection."), findsOneWidget);
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.textContaining('Completion'), findsNothing);

    repo.completeError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Completion s-1 540'), findsOneWidget);
  });

  testWidgets('Exit asks first; Keep going stays, Leave goes back', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Exit activity'));
    await tester.pumpAndSettle();
    expect(find.text('Leave the activity?'), findsOneWidget);
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 3'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Exit activity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Detail'), findsOneWidget);
    expect(find.textContaining('Completion'), findsNothing);
    expect(repo.completes, isEmpty);
  });

  testWidgets('the system back gesture asks too', (tester) async {
    await open(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Leave the activity?'), findsOneWidget);
  });

  testWidgets('the clock counts step time only and Finish sends it', (
    tester,
  ) async {
    await open(
      tester,
      prefs: {'activity_session_step_s-1': 2, 'activity_session_secs_s-1': 245},
    );
    expect(find.text('4:05'), findsOneWidget, reason: 'not 3 hours');
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('4:07'), findsOneWidget);

    // In the background the clock stops.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 30));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('4:07'), findsOneWidget, reason: 'paused while away');
    expect(await SessionStepStore.readSeconds('s-1'), 247);

    await tester.tap(find.text('Finish activity'));
    await tester.pumpAndSettle();
    expect(repo.sentSeconds, [247]);
    expect(await SessionStepStore.readSeconds('s-1'), 0, reason: 'cleared');
  });

  testWidgets('reopening the session restores its step', (tester) async {
    await open(tester, prefs: {'activity_session_step_s-1': 2});
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('Finish activity'), findsOneWidget);
  });

  testWidgets('moving on saves the step for this session', (tester) async {
    await open(tester);
    await tester.tap(find.text('Next step'));
    await tester.pump();
    expect(await SessionStepStore.read('s-1'), 1);
  });

  testWidgets('large text lays out without overflow', (tester) async {
    await open(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('Get comfy'), findsOneWidget);
  });

  test('formatElapsed and splitStep', () {
    expect(formatElapsed(const Duration(minutes: 4, seconds: 12)), '4:12');
    expect(formatElapsed(const Duration(hours: 1, seconds: 5)), '1:00:05');
    expect(splitStep('Clap'), (title: 'Clap', detail: ''));
    expect(splitStep('A — b c').detail, 'B c');
    // No dash: a long one-sentence step is still a heading.
    expect(splitStep('High-five your child and celebrate their try'), (
      title: 'High-five your child and celebrate their try',
      detail: '',
    ));
    // Several sentences: the first is the heading.
    expect(splitStep('Point to a picture. Say its name slowly.'), (
      title: 'Point to a picture',
      detail: 'Say its name slowly.',
    ));
  });
}
