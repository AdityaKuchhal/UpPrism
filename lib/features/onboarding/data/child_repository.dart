import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';

/// Age in whole years and months, used for the live confirmation on the
/// child profile and for the supported-age check (FT-018, C-02/C-03).
class ChildAge {
  final int years;
  final int months;

  const ChildAge(this.years, this.months);

  /// This version supports children ages 1 to 5.
  static const minYears = 1;
  static const maxYears = 5;

  /// Null when [dob] is after [today].
  static ChildAge? of(DateTime dob, DateTime today) {
    final d = DateTime(dob.year, dob.month, dob.day);
    final t = DateTime(today.year, today.month, today.day);
    if (d.isAfter(t)) return null;
    var total = (t.year - d.year) * 12 + (t.month - d.month);
    if (t.day < d.day) total -= 1;
    return ChildAge(total ~/ 12, total % 12);
  }

  bool get isSupported => years >= minYears && years <= maxYears;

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

abstract class ChildRepository {
  /// Creates the child and the caller's owner caregiver row together.
  /// Returns the child id. Calling again with the same id is a no-op.
  Future<String> create(NewChild child);
}

/// supabase/migrations/20261207000000_create_child_profile.sql
class SupabaseChildRepository implements ChildRepository {
  const SupabaseChildRepository();

  @override
  Future<String> create(NewChild child) async {
    final dob = child.dateOfBirth;
    final id = await SupabaseService.client.rpc(
      'create_child_profile',
      params: {
        'p_child_id': child.id,
        'p_preferred_name': child.preferredName.trim(),
        'p_date_of_birth':
            '${dob.year.toString().padLeft(4, '0')}-'
            '${dob.month.toString().padLeft(2, '0')}-'
            '${dob.day.toString().padLeft(2, '0')}',
        'p_gender': child.gender?.value,
        'p_relationship': child.relationship.value,
      },
    );
    return id as String;
  }
}

final childRepositoryProvider = Provider<ChildRepository>(
  (_) => const SupabaseChildRepository(),
);
