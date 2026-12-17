import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../safety/guidance.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/theme_provider.dart';
import '../../theme/app_icons.dart';

/// Calm info note for fixed guidance copy (FT-057). Uses the info token,
/// never the error colour, and never truncates.
class GuidanceNote extends ConsumerWidget {
  final Guidance guidance;

  const GuidanceNote({super.key, required this.guidance});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Semantics(
      key: ValueKey('guidance-${guidance.id}'),
      container: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.space4),
        decoration: BoxDecoration(
          // A soft panel, no outline or coloured icon.
          color: scheme.textPrimary.withValues(
            alpha: scheme.isDark ? 0.06 : 0.04,
          ),
          borderRadius: AppRadius.lgRadius,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: ExcludeSemantics(
                child: Icon(
                  AppIcons.info,
                  size: 20,
                  color: scheme.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.space3),
            Expanded(
              child: Text(
                guidance.text,
                style: AppTypography.typeBody.copyWith(
                  color: scheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
