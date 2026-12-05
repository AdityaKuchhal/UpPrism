// Regression test: GoRouter runs `redirect:` while the Router widget is
// building its first frame. Any provider write inside the redirect throws
// Riverpod's "Tried to modify a provider while the widget tree was
// building", which showed up on every signed-out launch.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/core/router/app_routes.dart';
import 'package:upprism/core/router/route_guards.dart';
import 'package:upprism/features/auth/presentation/providers/auth_provider.dart';

const _unauth = AppAuthState(status: AuthStatus.unauthenticated);

// Mirrors appRouterProvider, with the auth state fixed to signed-out so no
// live Supabase session is needed.
final _routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    // A guarded route, so the signed-out branch redirects to sign-in.
    initialLocation: AppRoutes.home,
    redirect: (context, state) =>
        evaluateRedirectFor(_unauth, ref, state.matchedLocation),
    routes: [
      GoRoute(
        path: AppRoutes.home,
        builder: (_, __) => const Text('home'),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        builder: (_, __) => const Text('sign in'),
      ),
    ],
  );
});

class _App extends ConsumerWidget {
  const _App();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(routerConfig: ref.watch(_routerProvider));
  }
}

void main() {
  testWidgets('signed-out redirect on first build writes no provider', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: _App()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('sign in'), findsOneWidget);
  });
}
