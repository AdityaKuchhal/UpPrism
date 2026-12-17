import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../data/intro_seen_store.dart';
import '../../../../core/theme/app_icons.dart';

/// Debug builds only: clears the "intro seen" flag and opens the 3-slide
/// intro again, so it can be reviewed without reinstalling the app.
/// Renders nothing in profile and release builds.
class DebugIntroResetButton extends StatelessWidget {
  const DebugIntroResetButton({
    super.key,
    this.enabled = kDebugMode,
    this.compact = false,
  });

  /// Defaults to [kDebugMode]; overridable for tests.
  final bool enabled;

  /// Icon only, for screens with no room for the labelled button (it would
  /// push the layout past the fold in debug builds only).
  final bool compact;

  Future<void> _reset(BuildContext context) async {
    await IntroSeenStore.reset();
    if (context.mounted) context.go(AppRoutes.welcome);
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();
    if (compact) {
      return IconButton(
        icon: const Icon(AppIcons.bug, size: 20),
        tooltip: 'Debug: show intro again',
        onPressed: () => _reset(context),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TextButton.icon(
        icon: const Icon(AppIcons.bug, size: 18),
        label: const Text('Debug: show intro again'),
        onPressed: () => _reset(context),
      ),
    );
  }
}
