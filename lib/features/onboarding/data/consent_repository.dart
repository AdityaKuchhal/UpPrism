import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';

/// The consent wording the parent sees on "Before we begin" (FT-017).
/// Bump [version] whenever that wording changes: everyone is asked again,
/// and earlier acceptances stay in user_consents as they were.
class ConsentDocument {
  ConsentDocument._();

  static const version = '2026-12-06';

  /// The three required rows. "Terms and privacy" is one row but two
  /// records, so each can be revoked or re-versioned on its own later.
  static const productNotice = 'product_notice';
  static const childData = 'child_data';
  static const terms = 'terms';
  static const privacy = 'privacy';
  static const required = {productNotice, childData, terms, privacy};

  /// The optional "Plain-language summaries" opt-in.
  static const aiProcessing = 'ai_processing';

  /// The optional anonymous usage analytics opt-in (FT-056). Off until the
  /// parent turns it on in Privacy and consent.
  static const analytics = 'analytics';
}

/// One stored acceptance, as Privacy and consent lists it.
class ConsentRecord {
  final String type;
  final String documentVersion;
  final DateTime acceptedAt;
  final DateTime? revokedAt;

  const ConsentRecord({
    required this.type,
    required this.documentVersion,
    required this.acceptedAt,
    this.revokedAt,
  });

  bool get isActive => revokedAt == null;

  factory ConsentRecord.fromRow(Map<String, dynamic> row) => ConsentRecord(
    type: row['consent_type'] as String,
    documentVersion: row['document_version'] as String,
    acceptedAt: DateTime.parse(row['accepted_at'] as String).toLocal(),
    revokedAt: row['revoked_at'] == null
        ? null
        : DateTime.parse(row['revoked_at'] as String).toLocal(),
  );
}

abstract class ConsentRepository {
  /// Consent types this parent has accepted for the current
  /// [ConsentDocument.version] and not revoked.
  Future<Set<String>> acceptedTypes(String userId);

  /// One row per type, all stamped with [ConsentDocument.version].
  Future<void> accept(String userId, Set<String> types);

  /// Every acceptance this parent has made, newest first, revoked ones
  /// included (FT-056).
  Future<List<ConsentRecord>> history(String userId);

  /// Turns an optional consent ([ConsentDocument.aiProcessing] or
  /// [ConsentDocument.analytics]) on or off. Off keeps the record, revoked.
  Future<void> setOptional(String type, {required bool on});
}

/// Direct Supabase under RLS: parents read and insert only their own rows
/// (supabase/migrations/20261206000000_user_consents_insert.sql).
class SupabaseConsentRepository implements ConsentRepository {
  const SupabaseConsentRepository();

  @override
  Future<Set<String>> acceptedTypes(String userId) async {
    final rows = await SupabaseService.client
        .from('user_consents')
        .select('consent_type')
        .eq('user_id', userId)
        .eq('document_version', ConsentDocument.version)
        .isFilter('revoked_at', null);
    return {for (final row in rows) row['consent_type'] as String};
  }

  @override
  Future<void> accept(String userId, Set<String> types) async {
    await SupabaseService.client.from('user_consents').insert([
      for (final type in types)
        {
          'user_id': userId,
          'consent_type': type,
          'document_version': ConsentDocument.version,
        },
    ]);
  }

  @override
  Future<List<ConsentRecord>> history(String userId) async {
    final rows = await SupabaseService.client
        .from('user_consents')
        .select('consent_type, document_version, accepted_at, revoked_at')
        .eq('user_id', userId)
        .order('accepted_at', ascending: false);
    return [
      for (final row in rows)
        ConsentRecord.fromRow(Map<String, dynamic>.from(row)),
    ];
  }

  /// supabase/migrations/20270102000000_optional_consents.sql
  @override
  Future<void> setOptional(String type, {required bool on}) async {
    await SupabaseService.client.rpc(
      'set_optional_consent',
      params: {
        'p_type': type,
        'p_document_version': ConsentDocument.version,
        'p_on': on,
      },
    );
  }
}

final consentRepositoryProvider = Provider<ConsentRepository>(
  (_) => const SupabaseConsentRepository(),
);
