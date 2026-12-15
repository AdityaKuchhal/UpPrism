import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/supabase_service.dart';

/// The parent's own account (FT-055).
abstract class AccountRepository {
  /// Deletes the signed-in parent's account, their children and everything
  /// recorded about them. The server needs a sign-in from the last 10
  /// minutes and throws [ReauthRequired] otherwise.
  Future<void> deleteAccount();
}

/// Thrown when the server wants a fresh sign-in first.
class ReauthRequired implements Exception {
  const ReauthRequired();
}

/// supabase/migrations/20270101000000_delete_account.sql
class SupabaseAccountRepository implements AccountRepository {
  const SupabaseAccountRepository();

  @override
  Future<void> deleteAccount() async {
    try {
      await SupabaseService.client.rpc('delete_account');
    } on PostgrestException catch (e) {
      if (e.code == '28000') throw const ReauthRequired();
      rethrow;
    }
  }
}

final accountRepositoryProvider = Provider<AccountRepository>(
  (_) => const SupabaseAccountRepository(),
);
