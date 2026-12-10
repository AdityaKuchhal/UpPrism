import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  });

  bool fitsAge(int months) => months >= ageMinMonths && months <= ageMaxMonths;

  static const columns =
      'id, activity_key, version, title, domain_code, target_skill, '
      'age_min_months, age_max_months, difficulty, duration_minutes, '
      'materials, steps, benefits, safety_notes';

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
    );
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

abstract class ActivityRepository {
  /// Every published activity, by area, then youngest age, then title.
  /// Drafts and retired versions never come back (RLS, FT-005).
  Future<List<Activity>> published();
}

class SupabaseActivityRepository implements ActivityRepository {
  const SupabaseActivityRepository();

  @override
  Future<List<Activity>> published() async {
    final rows = await SupabaseService.client
        .from('activities')
        .select(Activity.columns)
        .eq('status', 'published')
        .order('domain_code')
        .order('age_min_months')
        .order('title');
    return [for (final r in rows) Activity.fromRow(r)];
  }
}

final activityRepositoryProvider = Provider<ActivityRepository>(
  (_) => const SupabaseActivityRepository(),
);

/// The published library, loaded once per session.
final publishedActivitiesProvider = FutureProvider<List<Activity>>(
  (ref) => ref.watch(activityRepositoryProvider).published(),
);
