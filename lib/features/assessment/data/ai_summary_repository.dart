import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_result.dart';
import '../../../core/network/app_api_client.dart';
import '../../../core/network/app_error.dart';

/// One area's or one activity's line in the summary.
class SummaryLine {
  final String key;
  final String text;

  const SummaryLine(this.key, this.text);
}

/// The parent summary for a child's latest questionnaire (FT-037/038,
/// SCRUM-124). Written by the model when the parent agreed to it, or the
/// pre-written wording otherwise; the server decides and checks both.
class AiSummary {
  final String summary;
  final List<SummaryLine> strengths;
  final List<SummaryLine> focusAreas;

  /// Keyed by activity id.
  final Map<String, String> activityRationales;

  /// True when the model wrote it; false for the pre-written wording.
  final bool written;
  final String disclaimer;

  /// Asking again later may get the written summary.
  final bool retryable;

  const AiSummary({
    required this.summary,
    required this.strengths,
    required this.focusAreas,
    required this.activityRationales,
    required this.written,
    required this.disclaimer,
    required this.retryable,
  });

  factory AiSummary.fromJson(Map<String, dynamic> j) {
    List<SummaryLine> lines(Object? raw, String key) => [
      for (final e in (raw as List? ?? const []).cast<Map<String, dynamic>>())
        SummaryLine(e[key] as String, e['text'] as String),
    ];
    return AiSummary(
      summary: j['summary'] as String,
      strengths: lines(j['strengths'], 'domain_code'),
      focusAreas: lines(j['focus_areas'], 'domain_code'),
      activityRationales: {
        for (final l in lines(j['activity_rationales'], 'activity_id'))
          l.key: l.text,
      },
      written: j['source'] == 'ai',
      disclaimer: j['disclaimer'] as String? ?? '',
      retryable: j['retryable'] == true,
    );
  }
}

class AiSummaryRepository {
  final AppApiClient _api;

  AiSummaryRepository(this._api);

  /// Null when there's nothing to summarise yet (no finished questionnaire
  /// with focus areas and a plan). Throws on any other failure.
  Future<AiSummary?> forChild(String childId) async {
    final result = await _api.post<AiSummary>(
      '/ai/summary',
      body: {'child_id': childId},
      parse: (json) => AiSummary.fromJson(json as Map<String, dynamic>),
    );
    return switch (result) {
      ApiSuccess(:final data) => data,
      // 409: no finished questionnaire with focus areas and a plan yet.
      ApiFailure(:final error) when error is ConflictError => null,
      ApiFailure(:final error) => throw error,
    };
  }
}

final aiSummaryRepositoryProvider = Provider<AiSummaryRepository>(
  (ref) => AiSummaryRepository(ref.watch(appApiClientProvider)),
);

/// Kept for the session: the server reuses a saved summary anyway, so this
/// only saves round trips. Invalidate after a new questionnaire or plan.
final aiSummaryProvider = FutureProvider.family<AiSummary?, String>((
  ref,
  childId,
) async {
  try {
    return await ref.watch(aiSummaryRepositoryProvider).forChild(childId);
  } catch (e) {
    // The screens hide the card; the cause only goes to the log.
    debugPrint('Loading the summary failed: $e');
    rethrow;
  }
});
