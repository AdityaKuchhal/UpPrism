// FT-018: Create child profile.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/core/monitoring/analytics_service.dart';
import 'package:upprism/core/router/app_routes.dart';
import 'package:upprism/features/auth/data/auth_gateway.dart';
import 'package:upprism/features/onboarding/data/child_repository.dart';
import 'package:upprism/features/onboarding/presentation/pages/child_profile_page.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';

import '../auth/fake_auth_gateway.dart';

class _FakeChildren implements ChildRepository {
  final List<NewChild> created = [];
  Completer<void>? gate;
  bool fail = false;

  @override
  Future<String> create(NewChild child) async {
    created.add(child);
    if (gate != null) await gate!.future;
    if (fail) throw Exception('timeout');
    return child.id;
  }

  @override
  Future<AssessmentEligibility> eligibility(String childId) =>
      throw UnimplementedError();
}

class _Host {
  final children = _FakeChildren();
  final gateway = FakeAuthGateway();
  DateTime? nextDob;
  late final ProviderContainer container;

  Widget build() {
    final router = GoRouter(
      initialLocation: AppRoutes.onboardingChildProfile,
      routes: [
        GoRoute(
          path: AppRoutes.onboardingChildProfile,
          builder: (_, _) => ChildProfilePage(pickDate: (_, _) async => nextDob),
        ),
        GoRoute(
          path: AppRoutes.onboardingAssessment,
          builder: (_, _) => const Text('CHECK-IN INTRO'),
        ),
        GoRoute(
          path: AppRoutes.signIn,
          builder: (_, _) => const Text('SIGN IN'),
        ),
      ],
    );
    container = ProviderContainer(
      overrides: [
        childRepositoryProvider.overrideWithValue(children),
        authGatewayProvider.overrideWithValue(gateway),
        // Not enabled, so nothing is sent.
        analyticsServiceProvider.overrideWithValue(AnalyticsService()),
      ],
    );
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    );
  }
}

DateTime _yearsMonthsAgo(int years, int months) {
  final now = DateTime.now();
  return DateTime(now.year - years, now.month - months, 1);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _fill(
  WidgetTester tester,
  _Host host, {
  String? name = 'Maya',
  DateTime? dob,
  String? relationship = 'Mother',
}) async {
  if (name != null) {
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('child-name')),
        matching: find.byType(EditableText),
      ),
      name,
    );
    await tester.pump();
  }
  if (dob != null) {
    host.nextDob = dob;
    await _tap(tester, find.byKey(const ValueKey('child-dob')));
  }
  if (relationship != null) await _tap(tester, find.text(relationship));
}

void main() {
  group('ChildAge', () {
    final today = DateTime(2026, 12, 6);

    test('whole years and months', () {
      final age = ChildAge.of(DateTime(2024, 3, 6), today)!;
      expect((age.years, age.months), (2, 9));
      expect(age.label, '2 years, 9 months');
    });

    test('a month is not complete until the day comes round', () {
      final age = ChildAge.of(DateTime(2024, 3, 7), today)!;
      expect((age.years, age.months), (2, 8));
    });

    test('singular units', () {
      expect(ChildAge.of(DateTime(2025, 12, 6), today)!.label, '1 year');
      expect(ChildAge.of(DateTime(2025, 11, 6), today)!.label, '1 year, 1 month');
      expect(ChildAge.of(DateTime(2026, 7, 6), today)!.label, '5 months');
    });

    test('future dates are invalid', () {
      expect(ChildAge.of(DateTime(2026, 12, 7), today), isNull);
    });

    test('supported ages are 1 to 5', () {
      expect(ChildAge.of(DateTime(2026, 1, 1), today)!.isSupported, isFalse);
      expect(ChildAge.of(DateTime(2025, 12, 6), today)!.isSupported, isTrue);
      expect(ChildAge.of(DateTime(2020, 12, 7), today)!.isSupported, isTrue);
      expect(ChildAge.of(DateTime(2020, 12, 6), today)!.isSupported, isFalse);
    });
  });

  group('child profile screen', () {
    testWidgets('empty form shows required errors and saves nothing', (
      tester,
    ) async {
      final host = _Host();
      await tester.pumpWidget(host.build());
      await tester.pumpAndSettle();

      await _tap(tester, find.text('Continue'));

      expect(find.text('This field is required.'), findsNWidgets(3));
      expect(host.children.created, isEmpty);
    });

    testWidgets('a valid date of birth confirms the age live', (tester) async {
      final host = _Host();
      await tester.pumpWidget(host.build());
      await tester.pumpAndSettle();

      await _fill(tester, host, dob: _yearsMonthsAgo(2, 3), relationship: null);

      expect(
        find.text(
          'Maya is 2 years, 3 months. Their questions will match this age.',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('an unsupported age is explained and blocks saving', (
      tester,
    ) async {
      final host = _Host();
      await tester.pumpWidget(host.build());
      await tester.pumpAndSettle();

      await _fill(tester, host, dob: _yearsMonthsAgo(6, 1));
      expect(
        find.text('This version currently supports children ages 1 to 5.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Continue'));
      expect(host.children.created, isEmpty);
      expect(find.text('CHECK-IN INTRO'), findsNothing);
    });

    testWidgets('gender is optional and offers Prefer not to say', (
      tester,
    ) async {
      final host = _Host();
      await tester.pumpWidget(host.build());
      await tester.pumpAndSettle();
      expect(find.text('Prefer not to say'), findsOneWidget);

      await _fill(tester, host, dob: _yearsMonthsAgo(3, 0));
      await _tap(tester, find.text('Continue'));

      final saved = host.children.created.single;
      expect(saved.gender, isNull);
      expect(saved.relationship, CaregiverRelationship.mother);
      expect(saved.preferredName, 'Maya');
      expect(find.text('CHECK-IN INTRO'), findsOneWidget);
    });

    testWidgets('a save stores the child by id and routes to the check-in', (
      tester,
    ) async {
      final host = _Host();
      await tester.pumpWidget(host.build());
      await tester.pumpAndSettle();

      await _fill(tester, host, dob: _yearsMonthsAgo(4, 2), relationship: 'Father');
      await _tap(tester, find.text('Prefer not to say'));
      await _tap(tester, find.text('Continue'));

      final saved = host.children.created.single;
      expect(saved.gender, ChildGender.preferNotToSay);
      expect(host.container.read(childNotifierProvider)?.id, saved.id);
      expect(find.text('CHECK-IN INTRO'), findsOneWidget);
    });

    testWidgets('a second tap while saving creates nothing new', (
      tester,
    ) async {
      final host = _Host();
      host.children.gate = Completer<void>();
      await tester.pumpWidget(host.build());
      await tester.pumpAndSettle();

      await _fill(tester, host, dob: _yearsMonthsAgo(2, 0));
      final button = find.text('Continue');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      await tester.tap(button, warnIfMissed: false);
      await tester.pump();

      expect(host.children.created, hasLength(1));
      host.children.gate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('a failed save keeps the form and retries with the same id', (
      tester,
    ) async {
      final host = _Host();
      host.children.fail = true;
      await tester.pumpWidget(host.build());
      await tester.pumpAndSettle();

      await _fill(tester, host, dob: _yearsMonthsAgo(2, 0));
      await _tap(tester, find.text('Continue'));
      expect(
        find.text(
          'We couldn\'t save this yet. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Maya'), findsOneWidget);

      host.children.fail = false;
      await _tap(tester, find.text('Continue'));
      expect(host.children.created, hasLength(2));
      expect(host.children.created[0].id, host.children.created[1].id);
      expect(find.text('CHECK-IN INTRO'), findsOneWidget);
    });

    testWidgets('Back leaves onboarding and saves nothing', (tester) async {
      final host = _Host();
      await tester.pumpWidget(host.build());
      await tester.pumpAndSettle();

      await _tap(tester, find.bySemanticsLabel('Back'));

      expect(host.gateway.signOutCalls, 1);
      expect(host.children.created, isEmpty);
      expect(find.text('SIGN IN'), findsOneWidget);
    });
  });
}
