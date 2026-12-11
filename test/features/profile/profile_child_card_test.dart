// FT-020: the Profile child card and its Edit entry.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:upprism/core/router/app_routes.dart';
import 'package:upprism/features/onboarding/domain/models/child_model.dart';
import 'package:upprism/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:upprism/features/profile/presentation/pages/profile_page.dart';

void main() {
  testWidgets('shows the child and Edit opens the edit form', (tester) async {
    final now = DateTime.now();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(childNotifierProvider.notifier)
        .setChild(
          ChildModel(
            id: 'child-1',
            parentId: 'user-1',
            name: 'Maya',
            dateOfBirth: DateTime(now.year - 2, now.month - 8, 1),
            gender: '',
            ageGroup: '2-3',
            createdAt: now,
            updatedAt: now,
          ),
        );
    final router = GoRouter(
      initialLocation: AppRoutes.profile,
      routes: [
        GoRoute(
          path: AppRoutes.profile,
          builder: (_, _) => const ProfilePage(),
        ),
        GoRoute(
          path: AppRoutes.editChild,
          builder: (_, _) => const Text('EDIT CHILD'),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Maya'), findsOneWidget);
    expect(find.text('2 years, 8 months'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Edit Maya'));
    await tester.pumpAndSettle();
    expect(find.text('EDIT CHILD'), findsOneWidget);
  });
}
