import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../network/timeout_client.dart';

class SupabaseService {
  SupabaseService._();

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
      httpClient: TimeoutHttpClient(),
      // The password reset link is handled by PasswordRecoveryNotifier
      // (FT-015), which needs to know when the link fails (A-08). Left on,
      // the SDK would also try to exchange the same one-time code.
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
  }

  static SupabaseClient get client => Supabase.instance.client;

  static GoTrueClient get auth => client.auth;

  static User? get currentUser => auth.currentUser;

  static bool get isAuthenticated => currentUser != null;

  static Stream<AuthState> get authStateChanges => auth.onAuthStateChange;
}
