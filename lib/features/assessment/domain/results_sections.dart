import '../data/assessment_repository.dart';
import 'questionnaire_flow.dart';

/// The results screen's three sections (FT-031): Domains to focus on,
/// Still building and Strengths.
///
/// Sections follow the stage scoring gave each domain (scoring v2):
/// Emerging (0-40%) is a focus area, Building (41-70%) is still building
/// and Consistent (71-100%) is a strength. Focus holds exactly [focusSize]:
/// the weakest Emerging domains, filled up with the next weakest when
/// fewer than three are Emerging. Emerging domains past the third go to
/// Still building. A parent can swap a focus area only with a
/// still-building domain; strengths are locked.
class ResultsSections {
  static const focusSize = 3;

  final List<DomainResult> focus;
  final List<DomainResult> stillBuilding;
  final List<DomainResult> strengths;

  const ResultsSections._(this.focus, this.stillBuilding, this.strengths);

  factory ResultsSections.suggested(List<DomainResult> results) {
    final sorted = [...results]..sort(_weakestFirst);
    // Weakest first, so the first three are the weakest Emerging domains,
    // or all of them plus the closest weakest when fewer than three.
    final focus = sorted.take(focusSize).toList();
    final rest = [for (final r in sorted) if (!focus.contains(r)) r];
    return ResultsSections._(
      focus,
      [for (final r in rest) if (r.displayLevel != 'Consistent') r],
      [for (final r in rest) if (r.displayLevel == 'Consistent') r],
    );
  }

  bool get canBuildPlan => focus.length == focusSize;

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
