import '../data/assessment_repository.dart';
import 'questionnaire_flow.dart';

/// The results screen's three sections (FT-031): Domains to focus on,
/// Still building and Strengths.
///
/// Sections follow the stage scoring gave each domain (scoring v2):
/// Emerging (0-40%) is a focus area, Building (41-70%) is still building
/// and Consistent (71-100%) is a strength. Focus always holds at least
/// [minFocus]: with fewer Emerging domains, the weakest of the rest fill
/// it. A parent can swap a focus area only with a still-building domain,
/// so the number of focus areas never changes.
class ResultsSections {
  static const minFocus = 3;

  final List<DomainResult> focus;
  final List<DomainResult> stillBuilding;
  final List<DomainResult> strengths;

  const ResultsSections._(this.focus, this.stillBuilding, this.strengths);

  factory ResultsSections.suggested(List<DomainResult> results) {
    final sorted = [...results]..sort(_weakestFirst);
    final focus = [for (final r in sorted) if (r.displayLevel == 'Emerging') r];
    for (final r in sorted) {
      if (focus.length >= minFocus) break;
      if (!focus.contains(r)) focus.add(r);
    }
    final rest = [for (final r in sorted) if (!focus.contains(r)) r];
    return ResultsSections._(
      focus,
      [for (final r in rest) if (r.displayLevel != 'Consistent') r],
      [for (final r in rest) if (r.displayLevel == 'Consistent') r],
    );
  }

  bool get canBuildPlan => focus.length >= minFocus;

  /// Puts [domainCode], which must be still building, in focus slot
  /// [slot]; the domain it replaces goes back to Still building. (A
  /// Consistent domain only fills focus when nothing is still building,
  /// so it can't be swapped out.)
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
