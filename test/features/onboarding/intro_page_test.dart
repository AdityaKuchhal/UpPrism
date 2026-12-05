// FT-010: splash routing and the 3-slide intro (Skip, Continue, Get
// started, "I already have an account", trust line, 200% text).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:upprism/core/router/app_routes.dart';
import 'package:upprism/features/onboarding/data/intro_seen_store.dart';
import 'package:upprism/features/onboarding/presentation/pages/intro_page.dart';
import 'package:upprism/features/onboarding/presentation/widgets/debug_intro_reset_button.dart';

/// Hosts the intro at /welcome with stub Sign up / Sign in pages.
Widget _host({double textScale = 1.0}) {
  final router = GoRouter(
    initialLocation: AppRoutes.welcome,
    routes: [
      GoRoute(path: AppRoutes.welcome, builder: (_, _) => const IntroPage()),
      GoRoute(
        path: AppRoutes.signUp,
        builder: (_, _) => const Text('SIGN UP PAGE'),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        builder: (_, _) => const Text('SIGN IN PAGE'),
      ),
    ],
  );
  return ProviderScope(
    child: MaterialApp.router(
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ),
  );
}

Finder get _primary => find.byKey(const ValueKey('intro-primary'));

Future<void> _setPhone(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<bool> _introSeen() async =>
    (await SharedPreferences.getInstance()).getBool(IntroSeenStore.key) ??
    false;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('splashDestination', () {
    test('signed in goes Home regardless of the intro flag', () {
      expect(
        splashDestination(isAuthenticated: true, introSeen: false),
        AppRoutes.home,
      );
      expect(
        splashDestination(isAuthenticated: true, introSeen: true),
        AppRoutes.home,
      );
    });

    test('first launch shows the intro', () {
      expect(
        splashDestination(isAuthenticated: false, introSeen: false),
        AppRoutes.welcome,
      );
    });

    test('returning signed-out user goes to Sign in', () {
      expect(
        splashDestination(isAuthenticated: false, introSeen: true),
        AppRoutes.signIn,
      );
    });
  });

  group('DebugIntroResetButton', () {
    testWidgets('hidden when disabled (release builds)', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: DebugIntroResetButton(enabled: false)),
        ),
      );
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('clears the flag and opens the intro', (tester) async {
      await IntroSeenStore.markSeen();
      final router = GoRouter(
        initialLocation: AppRoutes.signIn,
        routes: [
          GoRoute(
            path: AppRoutes.signIn,
            builder: (_, _) =>
                const Scaffold(body: DebugIntroResetButton(enabled: true)),
          ),
          GoRoute(
            path: AppRoutes.welcome,
            builder: (_, _) => const Text('INTRO'),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      expect(find.text('INTRO'), findsOneWidget);
      expect(await IntroSeenStore.isSeen(), isFalse);
    });
  });

  group('IntroSeenStore', () {
    test('defaults to unseen and persists markSeen', () async {
      expect(await IntroSeenStore.isSeen(), isFalse);
      await IntroSeenStore.markSeen();
      expect(await IntroSeenStore.isSeen(), isTrue);
    });
  });

  group('IntroPage', () {
    testWidgets(
      'has exactly 3 slides; Continue walks them, Skip hides on the last',
      (tester) async {
        await _setPhone(tester, const Size(402, 874));
        await tester.pumpWidget(_host());
        await tester.pumpAndSettle();

        expect(IntroCopy.slides, hasLength(3));
        expect(find.text(IntroCopy.slides[0].title), findsOneWidget);
        expect(find.text(IntroCopy.skip), findsOneWidget);
        expect(find.text(IntroCopy.next), findsOneWidget);

        await tester.tap(_primary);
        await tester.pumpAndSettle();
        expect(find.text(IntroCopy.slides[1].title), findsOneWidget);
        expect(find.text(IntroCopy.skip), findsOneWidget);

        await tester.tap(_primary);
        await tester.pumpAndSettle();
        expect(find.text(IntroCopy.slides[2].title), findsOneWidget);
        expect(find.text(IntroCopy.skip), findsNothing);
        expect(find.text(IntroCopy.getStarted), findsOneWidget);
      },
    );

    testWidgets('swiping moves between slides', (tester) async {
      await _setPhone(tester, const Size(402, 874));
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text(IntroCopy.slides[1].title), findsOneWidget);
    });

    testWidgets('Skip goes to Create account and marks the intro seen', (
      tester,
    ) async {
      await _setPhone(tester, const Size(402, 874));
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      await tester.tap(find.text(IntroCopy.skip));
      await tester.pumpAndSettle();
      expect(find.text('SIGN UP PAGE'), findsOneWidget);
      expect(await _introSeen(), isTrue);
    });

    testWidgets('Get started on the last slide goes to Create account', (
      tester,
    ) async {
      await _setPhone(tester, const Size(402, 874));
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      for (var i = 0; i < 3; i++) {
        await tester.tap(_primary);
        await tester.pumpAndSettle();
      }
      expect(find.text('SIGN UP PAGE'), findsOneWidget);
      expect(await _introSeen(), isTrue);
    });

    testWidgets('"I already have an account" goes to Sign in', (tester) async {
      await _setPhone(tester, const Size(402, 874));
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      await tester.tap(find.text(IntroCopy.haveAccount));
      await tester.pumpAndSettle();
      expect(find.text('SIGN IN PAGE'), findsOneWidget);
      expect(await _introSeen(), isTrue);
    });

    testWidgets('shows the trust line', (tester) async {
      await _setPhone(tester, const Size(402, 874));
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      expect(find.textContaining(IntroCopy.trustAges), findsOneWidget);
      expect(find.textContaining(IntroCopy.trustPrivate), findsOneWidget);
    });

    test('copy uses no diagnostic or treatment language', () {
      const banned = [
        'diagnos',
        'treat',
        'therap',
        'disorder',
        'delay',
        'autis',
        'adhd',
        'cure',
        'symptom',
        'clinical',
        'patient',
        'screening',
      ];
      final all = [
        for (final s in IntroCopy.slides) ...[s.title, s.body],
        IntroCopy.skip,
        IntroCopy.next,
        IntroCopy.getStarted,
        IntroCopy.haveAccount,
        IntroCopy.trustAges,
        IntroCopy.trustPrivate,
      ].join(' ').toLowerCase();
      for (final word in banned) {
        expect(
          all.contains(word),
          isFalse,
          reason: 'found "$word" in intro copy',
        );
      }
    });

    for (final size in const [Size(320, 568), Size(402, 874)]) {
      testWidgets(
        'no overflow at 200% text on ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          await _setPhone(tester, size);
          await tester.pumpWidget(_host(textScale: 2.0));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          for (var i = 0; i < 2; i++) {
            await tester.tap(_primary);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          expect(find.text(IntroCopy.getStarted), findsOneWidget);
        },
      );
    }
  });
}
