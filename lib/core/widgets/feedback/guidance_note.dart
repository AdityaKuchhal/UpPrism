import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../safety/guidance.dart';
import '../../theme/app_colors.dart';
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
    final info = AppColors.statusFor(AppColors.info, isDark: scheme.isDark);
    return Semantics(
      key: ValueKey('guidance-${guidance.id}'),
      container: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.space4),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: AppRadius.lgRadius,
          border: Border.all(color: scheme.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: ExcludeSemantics(
                child: Icon(AppIcons.info, size: 20, color: info),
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
