import '../../features/assessment/data/assessment_repository.dart';

/// Fixed, reviewed guidance copy (FT-057). Every line the app shows about
/// what UpPrism is not, or about talking to a professional, comes from here.
/// None of it comes from the AI summary, so the model can't change or drop
/// it. Wording rules: no diagnosis, condition or "delay" language, no
/// comparison with other children, nothing alarming.
class Guidance {
  final String id;
  final String text;

  const Guidance(this.id, this.text);
}

abstract final class GuidanceCopy {
  static const resultsFooter = Guidance(
    'results.not_diagnosis',
    "A snapshot of what you've seen at home, not a diagnosis.",
  );

  static String domainFooter(String date) =>
      'Based on your answers on $date. A snapshot, not a diagnosis.';

  static Guidance resultsProfessional(String? name) => Guidance(
    'results.talk_to_professional',
    'Some areas are still emerging. That is common, and the activities are '
        'made for it. If you ever want another view on how '
        '${_name(name)} is getting on, you can talk it over with '
        '${_possessive(name)} doctor or another professional you trust. You '
        'can show them these results.',
  );

  static Guidance domainProfessional(String? name) => Guidance(
    'domain.talk_to_professional',
    'If you have questions about this area, you can talk it over with '
        '${_possessive(name)} doctor or another professional you trust.',
  );

  static String _name(String? name) =>
      name == null || name.trim().isEmpty ? 'your child' : name.trim();

  static String _possessive(String? name) =>
      name == null || name.trim().isEmpty ? "your child's" : "${name.trim()}'s";

  /// Every fixed line, for the wording check in tests.
  static List<String> all(String? name) => [
    resultsFooter.text,
    domainFooter('1 December'),
    resultsProfessional(name).text,
    domainProfessional(name).text,
  ];
}

/// When the results suggest talking to a professional. Deterministic: it
/// only counts Emerging domains from the server's scoring.
abstract final class GuidanceRules {
  /// Results show the professional note from this many Emerging domains.
  static const emergingForResultsNote = 2;

  static bool _emerging(DomainResult d) =>
      d.displayLevel.toLowerCase() == 'emerging';

  static Guidance? forResults(AssessmentResults results) {
    final emerging = results.domains.where(_emerging).length;
    return emerging >= emergingForResultsNote
        ? GuidanceCopy.resultsProfessional(results.childName)
        : null;
  }

  static Guidance? forDomain(DomainResult result, {String? childName}) =>
      _emerging(result) ? GuidanceCopy.domainProfessional(childName) : null;
}
