import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';

/// This week's practice for one child (FT-051): counts and time only.
class PracticeWeek {
  final DateTime monday;

  /// Monday to Sunday: completed activities each day.
  final List<int> days;
  final int completed;
  final int seconds;

  /// Current focus areas by rank, with how many were done this week.
  final List<(String, int)> focusAreas;

  const PracticeWeek({
    required this.monday,
    required this.days,
    required this.completed,
    required this.seconds,
    required this.focusAreas,
  });

  /// Rounded up, so a short activity still shows a minute.
  int get minutes => (seconds / 60).ceil();

  factory PracticeWeek.fromJson(Map<String, dynamic> j) => PracticeWeek(
    monday: DateTime.parse(j['monday'] as String),
    days: [
      for (final d in j['days'] as List)
        ((d as Map)['completed'] as num).toInt(),
    ],
    completed: (j['completed'] as num).toInt(),
    seconds: (j['seconds'] as num).toInt(),
    focusAreas: [
      for (final a in j['focus_areas'] as List)
        ((a as Map)['domain_code'] as String, (a['completed'] as num).toInt()),
    ],
  );
}

abstract class PracticeWeekRepository {
  /// The week holding [day], in the device's time zone.
  Future<PracticeWeek> week(String childId, DateTime day);
}

class SupabasePracticeWeekRepository implements PracticeWeekRepository {
  const SupabasePracticeWeekRepository();

  @override
  Future<PracticeWeek> week(String childId, DateTime day) async {
    final d = day.toLocal();
    final date =
        '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final json = await SupabaseService.client.rpc(
      'practice_week',
      params: {
        'p_child_id': childId,
        'p_for_date': date,
        'p_utc_offset_minutes': d.timeZoneOffset.inMinutes,
      },
    );
    return PracticeWeek.fromJson(Map<String, dynamic>.from(json as Map));
  }
}

final practiceWeekRepositoryProvider = Provider<PracticeWeekRepository>(
  (_) => const SupabasePracticeWeekRepository(),
);

final practiceWeekProvider = FutureProvider.autoDispose
    .family<PracticeWeek, String>(
      (ref, childId) => ref
          .watch(practiceWeekRepositoryProvider)
          .week(childId, DateTime.now()),
    );
