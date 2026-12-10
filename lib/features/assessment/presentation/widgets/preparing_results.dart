import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';

/// The steps between See results and the results screen (FT-039), in order:
/// send the answers, score them, choose the focus areas.
enum PrepStep { send, score, suggest }

/// Shown after See results while the server finalizes, scores and suggests
/// (FT-039). Plain steps, never "detecting" anything. On failure the failed
/// step is marked and Try again picks up from there; answers stay saved.
class PreparingResults extends ConsumerWidget {
  final String? childName;

  /// The step running now, or the one that failed.
  final PrepStep step;
  final bool failed;
  final VoidCallback onRetry;

  const PreparingResults({
    super.key,
    required this.childName,
    required this.step,
    required this.failed,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final name = childName?.trim();
    final hasName = name != null && name.isNotEmpty;
    final their = hasName ? "$name's" : 'your';
    final title = failed
        ? "Couldn't get the results ready"
        : 'Getting $their results ready';
    final body = failed
        ? '${hasName ? "$name's" : 'Your'} answers are saved. Check your '
              'connection and try again.'
        : 'This only takes a moment.';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.space5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.space6),
          Center(
            child: Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                color: scheme.primaryTint,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.spa_rounded, size: 56, color: scheme.primary),
            ),
          ),
          const SizedBox(height: AppSpacing.space5),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.typeTitle.copyWith(
                color: scheme.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.space2),
          Text(
            body,
            textAlign: TextAlign.center,
            style: AppTypography.typeBody.copyWith(color: scheme.textSecondary),
          ),
          const SizedBox(height: AppSpacing.space5),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: scheme.border),
            ),
            child: Column(
              children: [
                for (final s in PrepStep.values) ...[
                  if (s.index > 0) Divider(height: 1, color: scheme.border),
                  _StepRow(
                    title: _title(s, hasName ? name : null),
                    state: s.index < step.index
                        ? _State.done
                        : s != step
                        ? _State.waiting
                        : failed
                        ? _State.failed
                        : _State.running,
                    doneNote: _doneNote(s),
                  ),
                ],
              ],
            ),
          ),
          if (failed) ...[
            const SizedBox(height: AppSpacing.space5),
            AppButton.primary(
              label: 'Try again',
              icon: Icons.refresh_rounded,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }

  static String _title(PrepStep s, String? name) => switch (s) {
    PrepStep.send =>
      name == null ? 'Saving your answers' : "Saving $name's answers",
    PrepStep.score => 'Scoring each area',
    PrepStep.suggest => 'Choosing focus areas',
  };

  static String _doneNote(PrepStep s) => switch (s) {
    PrepStep.send => 'All answers saved',
    PrepStep.score => 'All 8 areas scored',
    PrepStep.suggest => 'Three to start with',
  };
}

enum _State { done, running, failed, waiting }

class _StepRow extends ConsumerWidget {
  final String title;
  final _State state;
  final String doneNote;

  const _StepRow({
    required this.title,
    required this.state,
    required this.doneNote,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final error = AppColors.statusFor(AppColors.error, isDark: isDark);
    final waiting = state == _State.waiting;
    final note = switch (state) {
      _State.done => doneNote,
      _State.running => 'Working on it',
      _State.failed => "Couldn't finish this step",
      _State.waiting => 'Waiting',
    };
    final Widget mark = switch (state) {
      _State.done => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: scheme.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.check_rounded, size: 18, color: scheme.onPrimary),
      ),
      _State.running => SizedBox(
        width: 28,
        height: 28,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: scheme.primary,
          ),
        ),
      ),
      _State.failed => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.priority_high_rounded, size: 16, color: error),
      ),
      _State.waiting => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: scheme.borderStrong, width: 1.5),
        ),
      ),
    };
    return Semantics(
      label: '$title. $note',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space4,
          vertical: AppSpacing.space3,
        ),
        child: Row(
          children: [
            mark,
            const SizedBox(width: AppSpacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.typeLabel.copyWith(
                      color: waiting
                          ? scheme.textSecondary
                          : scheme.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    note,
                    style: AppTypography.typeCaption.copyWith(
                      color: state == _State.failed
                          ? error
                          : scheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
