import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';

/// Age in whole years and months, used for the live confirmation on the
/// child profile and for the supported-age check (FT-018, C-02/C-03).
///
/// Same rule as the server's child_age_months() (FT-019): a month counts
/// once its day comes round. The server's answer is the one that decides
/// eligibility; this copy is for instant feedback on the form.
class ChildAge {
  final int years;
  final int months;

  const ChildAge(this.years, this.months);

  /// This version supports children ages 1 to 5: 12 to 71 months.
  static const minMonths = 12;
  static const maxMonths = 71;

  /// Null when [dob] is after [today].
  static ChildAge? of(DateTime dob, DateTime today) {
    final d = DateTime(dob.year, dob.month, dob.day);
    final t = DateTime(today.year, today.month, today.day);
    if (d.isAfter(t)) return null;
    var total = (t.year - d.year) * 12 + (t.month - d.month);
    if (t.day < d.day) total -= 1;
    return ChildAge(total ~/ 12, total % 12);
  }

  int get totalMonths => years * 12 + months;

  bool get isSupported => totalMonths >= minMonths && totalMonths <= maxMonths;

  /// Key for the legacy on-device question sets ('1-2' to '4-5') until the
  /// versioned bank replaces them (FT-022). Five-year-olds use '4-5'.
  String get legacyAgeGroup {
    final start = years.clamp(1, 4);
    return '$start-${start + 1}';
  }

  /// "2 years, 8 months", "1 year", "5 months".
  String get label {
    String unit(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
    if (years == 0) return unit(months, 'month');
    if (months == 0) return unit(years, 'year');
    return '${unit(years, 'year')}, ${unit(months, 'month')}';
  }
}

/// Stored values for the optional gender chips.
enum ChildGender {
  girl('Girl'),
  boy('Boy'),
  preferNotToSay('Prefer not to say');

  final String label;
  const ChildGender(this.label);

  String get value => switch (this) {
    ChildGender.girl => 'girl',
    ChildGender.boy => 'boy',
    ChildGender.preferNotToSay => 'prefer_not_to_say',
  };

  /// Null for no answer or anything unknown.
  static ChildGender? fromValue(String? value) =>
      values.where((g) => g.value == value).firstOrNull;
}

/// Stored values for the relationship chips (child_caregivers.relationship_type).
enum CaregiverRelationship {
  mother('Mother'),
  father('Father'),
  grandparent('Grandparent'),
  guardian('Guardian'),
  therapist('Therapist'),
  other('Other');

  final String label;
  const CaregiverRelationship(this.label);

  String get value => name;

  /// Null for the legacy 'parent' value, so an edit asks again.
  static CaregiverRelationship? fromValue(String? value) =>
      values.where((r) => r.value == value).firstOrNull;
}

class NewChild {
  /// Generated once per form so a retry creates nothing new.
  final String id;
  final String preferredName;
  final DateTime dateOfBirth;
  final ChildGender? gender;
  final CaregiverRelationship relationship;

  const NewChild({
    required this.id,
    required this.preferredName,
    required this.dateOfBirth,
    required this.gender,
    required this.relationship,
  });
}

/// The server's answer to "can this child start a check-in today?"
/// (child_assessment_eligibility, FT-019).
class AssessmentEligibility {
  final int? ageMonths;
  final bool supported;

  /// The question bank version a check-in started now would use. Null when
  /// the age isn't supported or no version is active.
  final String? questionBankVersionId;

  const AssessmentEligibility({
    required this.ageMonths,
    required this.supported,
    required this.questionBankVersionId,
  });

  factory AssessmentEligibility.fromRow(Map<String, dynamic> row) =>
      AssessmentEligibility(
        ageMonths: row['age_months'] as int?,
        supported: row['supported'] as bool? ?? false,
        questionBankVersionId: row['question_bank_version_id'] as String?,
      );

  bool get canStart => supported && questionBankVersionId != null;
}

abstract class ChildRepository {
  /// Creates the child and the caller's owner caregiver row together.
  /// Returns the child id. Calling again with the same id is a no-op.
  Future<String> create(NewChild child);

  /// Age and eligibility worked out by the server on today's date.
  Future<AssessmentEligibility> eligibility(String childId);

  /// Saves edits to an existing child (FT-020). Past check-ins keep the
  /// age they started with.
  Future<void> update(NewChild child);

  /// Deletes the child and everything recorded about them (FT-054). Owner
  /// only; the server refuses anyone else.
  Future<void> delete(String childId);
}

/// supabase/migrations/20261207000000_create_child_profile.sql
class SupabaseChildRepository implements ChildRepository {
  const SupabaseChildRepository();

  @override
  Future<String> create(NewChild child) async {
    final id = await SupabaseService.client.rpc(
      'create_child_profile',
      params: _params(child),
    );
    return id as String;
  }

  /// supabase/migrations/20261209000000_update_child_profile.sql
  @override
  Future<void> update(NewChild child) async {
    await SupabaseService.client.rpc(
      'update_child_profile',
      params: _params(child),
    );
  }

  /// supabase/migrations/20261231000000_delete_child.sql
  @override
  Future<void> delete(String childId) async {
    await SupabaseService.client.rpc(
      'delete_child',
      params: {'p_child_id': childId},
    );
  }

  static Map<String, dynamic> _params(NewChild child) {
    final dob = child.dateOfBirth;
    return {
      'p_child_id': child.id,
      'p_preferred_name': child.preferredName.trim(),
      'p_date_of_birth':
          '${dob.year.toString().padLeft(4, '0')}-'
          '${dob.month.toString().padLeft(2, '0')}-'
          '${dob.day.toString().padLeft(2, '0')}',
      'p_gender': child.gender?.value,
      'p_relationship': child.relationship.value,
    };
  }

  /// supabase/migrations/20261208000000_age_eligibility.sql
  @override
  Future<AssessmentEligibility> eligibility(String childId) async {
    final rows = await SupabaseService.client.rpc(
      'child_assessment_eligibility',
      params: {'p_child_id': childId},
    );
    return AssessmentEligibility.fromRow(
      Map<String, dynamic>.from((rows as List).single as Map),
    );
  }
}

final childRepositoryProvider = Provider<ChildRepository>(
  (_) => const SupabaseChildRepository(),
);
