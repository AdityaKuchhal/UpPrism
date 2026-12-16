import 'package:flutter_test/flutter_test.dart';
import 'package:upprism/features/assessment/data/ai_summary_repository.dart';

void main() {
  test('reads the server summary, keyed for each screen', () {
    final s = AiSummary.fromJson({
      'summary': 'Start with communication.',
      'strengths': [
        {'domain_code': 'gross_motor', 'text': 'Moves with confidence.'},
      ],
      'focus_areas': [
        {'domain_code': 'communication', 'text': 'Short chats help.'},
      ],
      'activity_rationales': [
        {'activity_id': 'a-1', 'text': 'Builds words.'},
      ],
      'source': 'ai',
      'disclaimer': "This isn't a diagnosis.",
      'run_id': 'r-1',
      'retryable': false,
      'retry_after_seconds': null,
    });
    expect(s.written, isTrue);
    expect(s.focusAreas.single.key, 'communication');
    expect(s.strengths.single.text, 'Moves with confidence.');
    expect(s.activityRationales, {'a-1': 'Builds words.'});
    expect(s.retryable, isFalse);
  });

  test('the pre-written wording is marked as not written by the model', () {
    final s = AiSummary.fromJson({
      'summary': 'Start with communication.',
      'strengths': [],
      'focus_areas': [],
      'activity_rationales': [],
      'source': 'fallback',
      'disclaimer': '',
      'run_id': null,
      'retryable': true,
      'retry_after_seconds': 60,
    });
    expect(s.written, isFalse);
    expect(s.retryable, isTrue);
    expect(s.activityRationales, isEmpty);
  });
}
