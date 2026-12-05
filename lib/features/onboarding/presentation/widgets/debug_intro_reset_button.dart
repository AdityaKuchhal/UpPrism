import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../data/intro_seen_store.dart';

/// Debug builds only: clears the "intro seen" flag and opens the 3-slide
/// intro again, so it can be reviewed without reinstalling the app.
/// Renders nothing in profile and release builds.
class DebugIntroResetButton extends StatelessWidget {
  const DebugIntroResetButton({super.key, this.enabled = kDebugMode});

  /// Defaults to [kDebugMode]; overridable for tests.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TextButton.icon(
        icon: const Icon(Icons.bug_report_outlined, size: 18),
        label: const Text('Debug: show intro again'),
        onPressed: () async {
          await IntroSeenStore.reset();
          if (context.mounted) context.go(AppRoutes.welcome);
        },
      ),
    );
  }
}
