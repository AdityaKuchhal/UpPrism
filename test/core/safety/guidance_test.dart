import 'package:flutter_test/flutter_test.dart';
import 'package:upprism/core/safety/guidance.dart';
import 'package:upprism/features/assessment/data/assessment_repository.dart';

DomainResult _d(String code, String level) => DomainResult(
  domainCode: code,
  rawScore: 1,
  maxScore: 10,
  percentage: 10,
  displayLevel: level,
  explanation: '',
);

AssessmentResults _results(List<String> levels) => AssessmentResults(
  assessmentId: 'a-1',
  childId: 'c-1',
  childName: 'Maya',
  submittedAt: DateTime(2026, 12, 3),
  domains: [for (final (i, l) in levels.indexed) _d('d$i', l)],
);

void main() {
  test('no fixed line claims or hints at a diagnosis', () {
    final banned = RegExp(
      r'\b(diagnosed|diagnoses|autis\w*|ASD|ADHD|delay\w*|disorder|'
      r'condition|symptom\w*|at risk|abnormal|behind|normal|urgent|'
      r'worr\w*)\b',
      caseSensitive: false,
    );
    for (final name in ['Maya', null, '']) {
      for (final line in GuidanceCopy.all(name)) {
        expect(banned.hasMatch(line), isFalse, reason: line);
      }
    }
  });

  test('results note shows from two Emerging areas', () {
    expect(
      GuidanceRules.forResults(_results(['Emerging', 'Building'])),
      isNull,
    );
    final g = GuidanceRules.forResults(
      _results(['Emerging', 'Emerging', 'Consistent']),
    );
    expect(g?.id, 'results.talk_to_professional');
    expect(g?.text, contains("Maya's doctor"));
  });

  test('domain note only for an Emerging area', () {
    expect(GuidanceRules.forDomain(_d('x', 'Building')), isNull);
    expect(
      GuidanceRules.forDomain(_d('x', 'Emerging'))?.text,
      contains("your child's doctor"),
    );
  });
}
