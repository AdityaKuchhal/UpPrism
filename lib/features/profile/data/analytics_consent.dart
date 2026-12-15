import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/monitoring/analytics_service.dart';
import '../../onboarding/data/consent_repository.dart';

/// Analytics runs only for a signed-in parent who opted in (FT-056,
/// Frontend Spec §11: never inferred from installation). Called when the
/// signed-in user changes and when the parent flips the switch.
Future<void> syncAnalyticsConsent(Ref ref, String? userId) async {
  final analytics = ref.read(analyticsServiceProvider);
  if (userId == null) {
    analytics.disable();
    return;
  }
  try {
    final types = await ref
        .read(consentRepositoryProvider)
        .acceptedTypes(userId);
    if (types.contains(ConsentDocument.analytics)) {
      analytics.enable();
    } else {
      analytics.disable();
    }
  } catch (_) {
    // Unknown means off.
    analytics.disable();
  }
}
