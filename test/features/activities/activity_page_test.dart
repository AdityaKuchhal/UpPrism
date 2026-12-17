// FT-042: activity detail.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/features/assessment/data/ai_summary_repository.dart';
import 'package:upprism/features/activities/data/activity_repository.dart';
import 'package:upprism/features/activities/presentation/pages/activity_page.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:upprism/core/theme/app_icons.dart';

import '../../helpers/a11y.dart';

const _story = Activity(
  id: 'a-1',
  key: 'story_time_0001',
  version: 1,
  title: 'Story time together',
  domainCode: 'communication',
  targetSkill: 'Names familiar pictures',
  ageMinMonths: 24,
  ageMaxMonths: 35,
  difficulty: 'easy',
  durationMinutes: 10,
  materials: ['A picture book', 'A comfy spot'],
  steps: ['Get comfy together', 'Point and name', 'Let them turn the page'],
  benefits: 'Helps with communication: hearing a word, then saying it.',
  safetyNotes: 'Stop if they lose interest; try again later.',
);

class _Repo implements ActivityRepository {
  Activity? reply = _story;
  bool fails = false;
  int reads = 0;
  final starts = <String>[];
  Object? startError;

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
  }) async {
    starts.add('$childId $activityId $recommendationId');
    if (startError != null) throw startError!;
    return ActivitySession(
      id: 's-1',
      activityId: activityId,
      recommendationId: recommendationId,
      startedAt: DateTime(2026, 12, 11),
      resumed: false,
    );
  }

  @override
  Future<Activity?> byId(String id) async {
    reads++;
    if (fails) throw Exception('offline');
    return reply;
  }

  @override
  Future<List<Activity>> published() async => const [];

  @override
  Future<List<RecommendedActivity>> todaysPlan(
    String childId, {
    DateTime? day,
  }) async => const [];
}

const _summary = AiSummary(
  summary: 'Your check-in points to communication as the place to start.',
  strengths: [],
  focusAreas: [SummaryLine('communication', 'Short chats help Maya.')],
  activityRationales: {'a-1': 'Naming things together builds words.'},
  written: true,
  disclaimer: "This isn't a diagnosis.",
  retryable: false,
);

void main() {
  late _Repo repo;
  setUp(() => repo = _Repo());

  Future<void> open(
    WidgetTester tester, {
    String location = '/activity/a-1',
    double textScale = 1,
    AiSummary? summary,
  }) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        activityRepositoryProvider.overrideWithValue(repo),
        aiSummaryProvider.overrideWith((ref, _) async => summary),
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
              initialLocation: location,
              routes: [
                GoRoute(path: '/home', builder: (_, __) => const Text('Home')),
                GoRoute(
                  path: '/activity/:activityId',
                  builder: (_, s) => ActivityPage(
                    activityId: s.pathParameters['activityId']!,
                    todaysPick: s.uri.queryParameters['from'] == 'pick',
                    recommendationId: s.uri.queryParameters['rec'],
                  ),
                ),
                GoRoute(
                  path: '/activity/:activityId/session/:sessionId',
                  builder: (_, s) => Text(
                    'Started ${s.pathParameters['activityId']} '
                    '${s.pathParameters['sessionId']}',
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
    // The checklist rows hold text and a 3:1 checkbox outline, which the
    // contrast probe misreads; contrast_test.dart checks the tokens.
    await expectAccessible(tester, contrast: false);
  });
  testWidgets('FT-059 a11y probe 2x', (tester) async {
    mockDeviceStorage();
    await open(tester, textScale: 2);
    await tester.pumpAndSettle();
    // The checklist rows hold text and a 3:1 checkbox outline, which the
    // contrast probe misreads; contrast_test.dart checks the tokens.
    await expectAccessible(tester, contrast: false);
  });
  testWidgets('shows the activity, its area, time, ages and why it helps', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Story time together'), findsOneWidget);
    expect(find.text('Names familiar pictures'), findsOneWidget);
    expect(find.text('Communication'), findsOneWidget);
    expect(find.text('10 min'), findsOneWidget);
    expect(find.text('Ages 2 to 3'), findsOneWidget);
    expect(find.text('Why this helps'), findsOneWidget);
    expect(find.textContaining('hearing a word'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
  });

  testWidgets('materials, then steps in order, then the safety note', (
    tester,
  ) async {
    await open(tester);
    final what = tester.getTopLeft(find.text('What you need')).dy;
    final book = tester.getTopLeft(find.text('A picture book')).dy;
    final how = tester.getTopLeft(find.text('How to do it')).dy;
    final ys = [
      for (final s in _story.steps) tester.getTopLeft(find.text(s)).dy,
    ];
    final note = tester.getTopLeft(find.textContaining('Stop if')).dy;
    expect(what < book && book < how, isTrue);
    expect(how < ys.first, isTrue);
    expect(ys, orderedEquals([...ys]..sort()));
    expect(ys.last < note, isTrue);
  });

  testWidgets('ticking a material marks it, ticking again clears it', (
    tester,
  ) async {
    await open(tester);
    expect(find.byIcon(AppIcons.check), findsNothing);
    await tester.tap(find.text('A picture book'));
    await tester.pump();
    expect(find.byIcon(AppIcons.check), findsOneWidget);
    await tester.tap(find.text('A picture book'));
    await tester.pump();
    expect(find.byIcon(AppIcons.check), findsNothing);
  });

  testWidgets("from Today's pick the top bar says so", (tester) async {
    await open(tester, location: '/activity/a-1?from=pick');
    expect(find.text("Today's pick"), findsOneWidget);
  });

  testWidgets('Start opens a session for this child and pick, then moves on', (
    tester,
  ) async {
    await open(tester, location: '/activity/a-1?from=pick&rec=r-9');
    await tester.tap(find.text('Start activity'));
    await tester.pumpAndSettle();
    expect(repo.starts, ['c-1 a-1 r-9']);
    expect(find.text('Started a-1 s-1'), findsOneWidget);
  });

  testWidgets('a failed start says so and stays on the activity', (
    tester,
  ) async {
    repo.startError = Exception('offline');
    await open(tester);
    await tester.tap(find.text('Start activity'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't start. Try again."), findsOneWidget);
    expect(find.text('Story time together'), findsOneWidget);
    expect(find.textContaining('Started a-1'), findsNothing);
  });

  testWidgets('an activity unpublished since opening shows the safe state', (
    tester,
  ) async {
    repo.startError = const ActivityUnavailableException();
    await open(tester);
    repo.reply = null;
    await tester.tap(find.text('Start activity'));
    await tester.pumpAndSettle();
    expect(find.text("This activity isn't available"), findsOneWidget);
  });

  testWidgets('a missing or unpublished activity shows a safe state', (
    tester,
  ) async {
    repo.reply = null;
    await open(tester);
    expect(find.text("This activity isn't available"), findsOneWidget);
    expect(find.text('Start activity'), findsNothing);
    await tester.tap(find.text('Back to Home'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a failed load offers Try again, which recovers', (tester) async {
    repo.fails = true;
    await open(tester);
    expect(find.text("Couldn't load this activity"), findsOneWidget);
    repo.fails = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Story time together'), findsOneWidget);
  });

  testWidgets('no materials hides What you need; no note hides the tip', (
    tester,
  ) async {
    repo.reply = const Activity(
      id: 'a-2',
      key: 'k',
      version: 1,
      title: 'Clap along',
      domainCode: 'gross_motor',
      targetSkill: 'Claps to a beat',
      ageMinMonths: 12,
      ageMaxMonths: 23,
      difficulty: 'easy',
      durationMinutes: 5,
      materials: [],
      steps: ['Clap'],
      benefits: 'Helps with movement.',
    );
    await open(tester);
    expect(find.text('What you need'), findsNothing);
    expect(find.byIcon(AppIcons.heart), findsNothing);
    expect(find.text('Ages 1 to 2'), findsOneWidget);
  });

  testWidgets('a step with a dash shows a title and its detail', (
    tester,
  ) async {
    repo.reply = const Activity(
      id: 'a-3',
      key: 'k',
      version: 1,
      title: 'Plate trace',
      domainCode: 'fine_motor',
      targetSkill: 'Draws shapes',
      ageMinMonths: 48,
      ageMaxMonths: 71,
      difficulty: 'easy',
      durationMinutes: 5,
      materials: ['Plate'],
      steps: ['Gather what you need — plate, paper', 'Trace around'],
      benefits: 'Helps with fine motor.',
    );
    await open(tester);
    expect(find.text('Gather what you need'), findsOneWidget);
    expect(find.text('Plate, paper'), findsOneWidget);
    expect(find.text('Trace around'), findsOneWidget);
  });

  testWidgets('shows why the activity was picked for the child', (
    tester,
  ) async {
    await open(tester, summary: _summary);
    expect(find.text('For Maya'), findsOneWidget);
    expect(find.text('Naming things together builds words.'), findsOneWidget);
  });

  testWidgets('no summary or no line for it shows nothing extra', (
    tester,
  ) async {
    await open(tester);
    expect(find.byKey(const ValueKey('activity-why-for-child')), findsNothing);
  });

  testWidgets('large text lays out without overflow', (tester) async {
    await open(tester, textScale: 1.6);
    expect(tester.takeException(), isNull);
    expect(find.text('Story time together'), findsOneWidget);
  });
}
