import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/app_config.dart';
import '../../data/auth_gateway.dart';
import '../../domain/auth_failure.dart';

/// Where a password reset (FT-015) stands. Anything but [none] pins the
/// router to /reset-password (see route_guards.dart).
enum PasswordRecovery {
  /// No reset link in play.
  none,

  /// A reset link just opened the app; its code is being checked.
  checking,

  /// The link was good: the parent can set a new password.
  ready,

  /// Used, expired, opened on another phone, or not a real link (A-08).
  failed,
}

/// Links the OS hands the app (the initial one included). A provider so
/// tests can feed links in.
final appLinkStreamProvider = Provider<Stream<Uri>>(
  (_) => AppLinks().uriLinkStream,
);

final _resetLink = Uri.parse(AppConfig.passwordResetRedirect);

bool isPasswordResetLink(Uri uri) =>
    uri.scheme == _resetLink.scheme && uri.host == _resetLink.host;

/// Listens for the reset link from the email and trades its one-time code
/// for a session. The link is never passed to the router or logged: it
/// only ever goes to Supabase.
class PasswordRecoveryNotifier extends Notifier<PasswordRecovery> {
  @override
  PasswordRecovery build() {
    final sub = ref.watch(appLinkStreamProvider).listen((uri) {
      if (isPasswordResetLink(uri)) unawaited(_open(uri));
    }, onError: (Object _) {});
    ref.onDispose(sub.cancel);
    return PasswordRecovery.none;
  }

  Future<void> _open(Uri link) async {
    state = PasswordRecovery.checking;
    try {
      await ref.read(authGatewayProvider).openResetLink(link);
      state = PasswordRecovery.ready;
    } on AuthFailure {
      state = PasswordRecovery.failed;
    }
  }

  /// The reset session ran out while the parent was on the form.
  void expired() => state = PasswordRecovery.failed;

  /// Done with the reset screen (saved, backed out, or asked for a new
  /// link): let the router go anywhere again.
  void finish() => state = PasswordRecovery.none;
}

final passwordRecoveryProvider =
    NotifierProvider<PasswordRecoveryNotifier, PasswordRecovery>(
      PasswordRecoveryNotifier.new,
    );
