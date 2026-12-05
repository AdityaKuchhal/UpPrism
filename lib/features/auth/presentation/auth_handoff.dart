import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/monitoring/analytics_event.dart';
import '../../../core/monitoring/analytics_service.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/navigation_service.dart';
import '../data/auth_gateway.dart';

/// After a parent becomes signed in (verified sign-up or sign-in): record
/// it, load their child for theming, then go Home. The route guards send
/// them on to whichever onboarding step they haven't finished yet, which
/// is what "resume at the correct onboarding step" relies on.
Future<void> completeAuthHandoff(
  BuildContext context,
  WidgetRef ref, {
  required AnalyticsEvent event,
}) async {
  final analytics = ref.read(analyticsServiceProvider);
  analytics.capture(event);
  final userId = ref.read(authGatewayProvider).currentUserId;
  if (userId != null) analytics.identify(userId);

  await NavigationService.loadActiveChildIfAny(ref);
  if (context.mounted) context.go(AppRoutes.home);
}
