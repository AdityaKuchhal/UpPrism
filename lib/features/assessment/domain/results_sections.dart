import '../data/assessment_repository.dart';
import 'questionnaire_flow.dart';

/// The results screen's three sections (FT-031): Domains to focus on,
/// Still building and Strengths.
///
/// The server decides the suggestion (suggest_priorities, FT-033): the three
/// lowest domains are focus, ranked; the rest are still building unless
/// Consistent, which are strengths. Ties go by questionnaire order. This
/// only lays out what it returned. A parent can swap a focus area only with
/// a still-building domain; strengths are locked.
class ResultsSections {
  static const focusSize = 3;

  final List<DomainResult> focus;
  final List<DomainResult> stillBuilding;
  final List<DomainResult> strengths;

  const ResultsSections._(this.focus, this.stillBuilding, this.strengths);

  /// Throws a [StateError] when [results] don't carry the server's
  /// suggestion, so the screen shows its retry instead of guessing.
  factory ResultsSections.suggested(List<DomainResult> results) {
    List<DomainResult> inSection(String section) => [
      for (final r in results)
        if (r.section == section) r,
    ]..sort(_weakestFirst);
    final focus = inSection('focus')
      ..sort((a, b) => (a.focusRank ?? 0).compareTo(b.focusRank ?? 0));
    final stillBuilding = inSection('still_building');
    final strengths = inSection('strengths');
    if (focus.length != focusSize ||
        focus.length + stillBuilding.length + strengths.length !=
            results.length) {
      throw StateError('Results have no suggested priorities');
    }
    return ResultsSections._(focus, stillBuilding, strengths);
  }

  bool get canBuildPlan => focus.length == focusSize;

  /// Puts [domainCode], which must be still building, in focus slot
  /// [slot]; the domain it replaces goes back to Still building. (A
  /// Consistent domain only fills focus when nothing is still building,
  /// so it can't be swapped out.)
  ResultsSections swap(int slot, String domainCode) {
    final incoming = stillBuilding.indexWhere(
      (r) => r.domainCode == domainCode,
    );
    if (slot < 0 || slot >= focus.length || incoming < 0) return this;
    final outgoing = focus[slot];
    final focusNext = [...focus]..[slot] = stillBuilding[incoming];
    final buildingNext = [...stillBuilding]
      ..removeAt(incoming)
      ..add(outgoing)
      ..sort(_weakestFirst);
    return ResultsSections._(focusNext, buildingNext, strengths);
  }

  /// Lowest percentage first, ties in questionnaire order: the order the
  /// server uses, kept when a swap sends a domain back.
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
