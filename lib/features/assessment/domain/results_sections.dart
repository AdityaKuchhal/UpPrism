import '../data/assessment_repository.dart';
import 'questionnaire_flow.dart';

/// The results screen's three sections (FT-031): Domains to focus on,
/// Still building and Strengths.
///
/// Focus starts as the three weakest domains. Every other domain at or
/// above [strengthThreshold] is a strength and stays put; the rest are
/// still building. A parent can swap a focus area only with a domain
/// that is still building, so focus always holds exactly three.
class ResultsSections {
  /// Percentage from which a domain counts as a strength. Proposed in
  /// SCRUM-57; the final value is still to be confirmed.
  static const strengthThreshold = 80.0;

  final List<DomainResult> focus;
  final List<DomainResult> stillBuilding;
  final List<DomainResult> strengths;

  const ResultsSections._(this.focus, this.stillBuilding, this.strengths);

  factory ResultsSections.suggested(List<DomainResult> results) {
    final sorted = [...results]..sort(_weakestFirst);
    final focus = sorted.take(3).toList();
    final rest = sorted.skip(3);
    return ResultsSections._(
      focus,
      [for (final r in rest) if (r.percentage < strengthThreshold) r],
      [for (final r in rest) if (r.percentage >= strengthThreshold) r],
    );
  }

  bool get canBuildPlan => focus.length == 3;

  /// Puts [domainCode], which must be still building, in focus slot
  /// [slot]; the domain it replaces goes back to Still building.
  ResultsSections swap(int slot, String domainCode) {
    final incoming = stillBuilding.indexWhere((r) => r.domainCode == domainCode);
    if (slot < 0 || slot >= focus.length || incoming < 0) return this;
    final outgoing = focus[slot];
    final focusNext = [...focus]..[slot] = stillBuilding[incoming];
    final buildingNext = [...stillBuilding]
      ..removeAt(incoming)
      ..add(outgoing)
      ..sort(_weakestFirst);
    return ResultsSections._(focusNext, buildingNext, strengths);
  }

  /// Lowest percentage first; ties keep questionnaire order, so the same
  /// results always give the same suggestion.
  static int _weakestFirst(DomainResult a, DomainResult b) {
    final byScore = a.percentage.compareTo(b.percentage);
    if (byScore != 0) return byScore;
    return _order(a.domainCode).compareTo(_order(b.domainCode));
  }

  static int _order(String code) {
    final i = QuestionnaireFlow.domains.indexWhere((d) => d.code == code);
    return i < 0 ? QuestionnaireFlow.domains.length : i;
  }

  /// Display name for a domain code, e.g. "Attention & Play".
  static String nameOf(String code) => QuestionnaireFlow.domains
      .firstWhere(
        (d) => d.code == code,
        orElse: () => QuestionnaireDomain(code, code),
      )
      .name;
}
