import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/services/supabase_service.dart';

/// One published version of a library activity (FT-035). [materials] and
/// [steps] keep the order they were written in.
class Activity {
  final String id;

  /// Stays the same across versions of this activity.
  final String key;
  final int version;
  final String title;
  final String domainCode;
  final String targetSkill;
  final int ageMinMonths;
  final int ageMaxMonths;
  final String difficulty;
  final int durationMinutes;
  final List<String> materials;
  final List<String> steps;

  /// Why it helps, in plain words.
  final String benefits;
  final String? safetyNotes;

  /// A plain explanation for the parent under each step (SCRUM-125): how
  /// to do it and why. Same length as [steps] when there are tips; a null
  /// entry is a step without one. Empty when the activity has none.
  final List<String?> stepTips;

  const Activity({
    required this.id,
    required this.key,
    required this.version,
    required this.title,
    required this.domainCode,
    required this.targetSkill,
    required this.ageMinMonths,
    required this.ageMaxMonths,
    required this.difficulty,
    required this.durationMinutes,
    required this.materials,
    required this.steps,
    required this.benefits,
    this.safetyNotes,
    this.stepTips = const [],
  });

  /// The tip for step [i], if it has one.
  String? tipFor(int i) => i < stepTips.length ? stepTips[i] : null;

  bool fitsAge(int months) => months >= ageMinMonths && months <= ageMaxMonths;

  static const columns =
      'id, activity_key, version, title, domain_code, target_skill, '
      'age_min_months, age_max_months, difficulty, duration_minutes, '
      'materials, steps, benefits, safety_notes, step_tips';

  factory Activity.fromRow(Map<String, dynamic> row) {
    final steps = _texts(row['steps']);
    if (steps.isEmpty) throw const FormatException('Activity has no steps');
    final notes = (row['safety_notes'] as String?)?.trim();
    return Activity(
      id: row['id'] as String,
      key: row['activity_key'] as String,
      version: row['version'] as int,
      title: row['title'] as String,
      domainCode: row['domain_code'] as String,
      targetSkill: row['target_skill'] as String,
      ageMinMonths: row['age_min_months'] as int,
      ageMaxMonths: row['age_max_months'] as int,
      difficulty: row['difficulty'] as String,
      durationMinutes: row['duration_minutes'] as int,
      materials: _texts(row['materials']),
      steps: steps,
      benefits: row['benefits'] as String,
      safetyNotes: notes == null || notes.isEmpty ? null : notes,
      stepTips: _tips(row['step_tips'], steps.length),
    );
  }

  /// Tips only count when there's one slot per step; anything else is
  /// ignored rather than shown against the wrong step.
  static List<String?> _tips(Object? value, int steps) {
    if (value is! List || value.length != steps) return const [];
    return List.unmodifiable([
      for (final v in value)
        v is String && v.trim().isNotEmpty ? v.trim() : null,
    ]);
  }

  static List<String> _texts(Object? value) {
    if (value is! List) throw const FormatException('Expected a list');
    return List.unmodifiable([
      for (final v in value)
        if (v is String && v.trim().isNotEmpty)
          v.trim()
        else
          throw const FormatException('Expected text items'),
    ]);
  }
}

/// One of the day's picks, chosen by the server's rules (FT-036). The first
/// (slot 1) is today's pick; the rest are "also for today".
class RecommendedActivity {
  final String recommendationId;
  final String activityId;
  final String activityKey;
  final String title;
  final String domainCode;

  /// priority_domain (one of the three focus areas) or low_score (filling in
  /// when the focus areas have nothing for this age).
  final String reasonCode;
  final int slot;
  final int durationMinutes;

  const RecommendedActivity({
    required this.recommendationId,
    required this.activityId,
    required this.activityKey,
    required this.title,
    required this.domainCode,
    required this.reasonCode,
    required this.slot,
    required this.durationMinutes,
  });

  bool get isTodaysPick => slot == 1;

  factory RecommendedActivity.fromRow(Map<String, dynamic> row) =>
      RecommendedActivity(
        recommendationId: row['recommendation_id'] as String,
        activityId: row['activity_id'] as String,
        activityKey: row['activity_key'] as String,
        title: row['title'] as String,
        domainCode: row['domain_code'] as String,
        reasonCode: row['reason_code'] as String,
        slot: row['slot'] as int,
        durationMinutes: row['duration_minutes'] as int,
      );
}

/// An open activity session (FT-043).
class ActivitySession {
  final String id;
  final String activityId;
  final String? recommendationId;
  final DateTime startedAt;

  /// True when Start was tapped again and the open session came back.
  final bool resumed;

  const ActivitySession({
    required this.id,
    required this.activityId,
    required this.recommendationId,
    required this.startedAt,
    required this.resumed,
  });

  factory ActivitySession.fromRow(Map<String, dynamic> row) => ActivitySession(
    id: row['session_id'] as String,
    activityId: row['activity_id'] as String,
    recommendationId: row['recommendation_id'] as String?,
    startedAt: DateTime.parse(row['started_at'] as String),
    resumed: row['resumed'] as bool,
  );
}

/// A finished session (FT-045). Engagement only, never a score.
class ActivityCompletion {
  final String sessionId;
  final String activityId;
  final DateTime completedAt;
  final Duration duration;

  /// True when Finish had already been recorded (a retry or second tap).
  final bool alreadyCompleted;

  const ActivityCompletion({
    required this.sessionId,
    required this.activityId,
    required this.completedAt,
    required this.duration,
    required this.alreadyCompleted,
  });

  factory ActivityCompletion.fromRow(Map<String, dynamic> row) =>
      ActivityCompletion(
        sessionId: row['session_id'] as String,
        activityId: row['activity_id'] as String,
        completedAt: DateTime.parse(row['completed_at'] as String),
        duration: Duration(seconds: (row['duration_seconds'] as num).toInt()),
        alreadyCompleted: row['already_completed'] as bool,
      );
}

/// The two optional answers after an activity (FT-046). Null is unanswered.
class ActivityFeedback {
  /// too_easy, just_right or too_difficult.
  final String? difficulty;

  /// low, moderate or high.
  final String? engagement;

  const ActivityFeedback({this.difficulty, this.engagement});

  factory ActivityFeedback.fromRow(Map<String, dynamic> row) =>
      ActivityFeedback(
        difficulty: row['difficulty'] as String?,
        engagement: row['engagement'] as String?,
      );
}

/// Start was refused because the activity is no longer published.
class ActivityUnavailableException implements Exception {
  const ActivityUnavailableException();
}

abstract class ActivityRepository {
  /// Every published activity, by area, then youngest age, then title.
  /// Drafts and retired versions never come back (RLS, FT-005).
  Future<List<Activity>> published();

  /// One published activity, or null when it doesn't exist, isn't
  /// published (any more) or its content is incomplete.
  Future<Activity?> byId(String id);

  /// The child's picks for [day] (today by default), in slot order. Made
  /// once per day on the server; asking again returns the same ones.
  Future<List<RecommendedActivity>> todaysPlan(String childId, {DateTime? day});

  /// Opens a session for [childId] doing [activityId], linked to the pick
  /// it came from when known. Tapping again (or a retry) returns the same
  /// open session. Throws [ActivityUnavailableException] when the activity
  /// isn't published any more.
  Future<ActivitySession> startSession(
    String childId,
    String activityId, {
    String? recommendationId,
  });

  /// Records Finish once; asking again returns the same completion.
  /// [activeSeconds] is the time spent on the steps, which the server saves
  /// as the duration (never more than the time since the session started).
  Future<ActivityCompletion> completeSession(
    String sessionId, {
    int? activeSeconds,
  });

  /// How many times [activityId] was finished for [childId] since Monday.
  Future<int> completedThisWeek(String childId, String activityId);

  /// Saves one or both answers for a finished session; an answer left null
  /// keeps what was saved before.
  Future<ActivityFeedback> saveFeedback(
    String sessionId, {
    String? difficulty,
    String? engagement,
  });
}

class SupabaseActivityRepository implements ActivityRepository {
  const SupabaseActivityRepository();

  @override
  Future<List<Activity>> published() async {
    // The API returns at most 1000 rows a request, so read in pages.
    const page = 1000;
    final all = <Activity>[];
    for (var from = 0; ; from += page) {
      final rows = await SupabaseService.client
          .from('activities')
          .select(Activity.columns)
          .eq('status', 'published')
          .order('domain_code')
          .order('age_min_months')
          .order('title')
          .order('id')
          .range(from, from + page - 1);
      for (final r in rows) {
        // An incomplete row is left out rather than failing the list.
        try {
          all.add(Activity.fromRow(r));
        } on FormatException {
          continue;
        }
      }
      if (rows.length < page) return all;
    }
  }

  @override
  Future<Activity?> byId(String id) async {
    final row = await SupabaseService.client
        .from('activities')
        .select(Activity.columns)
        .eq('id', id)
        .eq('status', 'published')
        .maybeSingle();
    if (row == null) return null;
    try {
      return Activity.fromRow(row);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<List<RecommendedActivity>> todaysPlan(
    String childId, {
    DateTime? day,
  }) async {
    final d = day ?? DateTime.now();
    final rows = await SupabaseService.client.rpc(
      'recommend_activities',
      params: {
        'p_child_id': childId,
        'p_for_date':
            '${d.year.toString().padLeft(4, '0')}-'
            '${d.month.toString().padLeft(2, '0')}-'
            '${d.day.toString().padLeft(2, '0')}',
      },
    );
    return [
      for (final r in rows as List)
        RecommendedActivity.fromRow(Map<String, dynamic>.from(r as Map)),
    ]..sort((a, b) => a.slot.compareTo(b.slot));
  }

  @override
  Future<ActivitySession> startSession(
    String childId,
    String activityId, {
    String? recommendationId,
  }) async {
    try {
      final rows = await SupabaseService.client.rpc(
        'start_activity_session',
        params: {
          'p_child_id': childId,
          'p_activity_id': activityId,
          'p_recommendation_id': recommendationId,
        },
      );
      return ActivitySession.fromRow(
        Map<String, dynamic>.from((rows as List).single as Map),
      );
    } on PostgrestException catch (e) {
      if (e.message == 'activity not available') {
        throw const ActivityUnavailableException();
      }
      rethrow;
    }
  }

  @override
  Future<ActivityCompletion> completeSession(
    String sessionId, {
    int? activeSeconds,
  }) async {
    final rows = await SupabaseService.client.rpc(
      'complete_activity_session',
      params: {'p_session_id': sessionId, 'p_active_seconds': activeSeconds},
    );
    return ActivityCompletion.fromRow(
      Map<String, dynamic>.from((rows as List).single as Map),
    );
  }

  @override
  Future<int> completedThisWeek(String childId, String activityId) async {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final rows = await SupabaseService.client
        .from('activity_sessions')
        .select('id')
        .eq('child_id', childId)
        .eq('activity_id', activityId)
        .eq('status', 'completed')
        .gte('completed_at', monday.toUtc().toIso8601String());
    return rows.length;
  }

  @override
  Future<ActivityFeedback> saveFeedback(
    String sessionId, {
    String? difficulty,
    String? engagement,
  }) async {
    final rows = await SupabaseService.client.rpc(
      'save_activity_feedback',
      params: {
        'p_session_id': sessionId,
        'p_difficulty': difficulty,
        'p_engagement': engagement,
      },
    );
    return ActivityFeedback.fromRow(
      Map<String, dynamic>.from((rows as List).single as Map),
    );
  }
}

final activityRepositoryProvider = Provider<ActivityRepository>(
  (_) => const SupabaseActivityRepository(),
);

/// The published library, loaded once per session.
final publishedActivitiesProvider = FutureProvider<List<Activity>>(
  (ref) => ref.watch(activityRepositoryProvider).published(),
);

/// Times an activity was finished this week, for the done screen.
final completedThisWeekProvider = FutureProvider.autoDispose
    .family<int, ({String childId, String activityId})>(
      (ref, key) => ref
          .watch(activityRepositoryProvider)
          .completedThisWeek(key.childId, key.activityId),
    );

/// One activity for the detail screen; null shows the unavailable state.
final activityByIdProvider = FutureProvider.autoDispose
    .family<Activity?, String>(
      (ref, id) => ref.watch(activityRepositoryProvider).byId(id),
    );
