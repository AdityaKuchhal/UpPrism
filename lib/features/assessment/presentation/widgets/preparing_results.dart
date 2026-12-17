import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/feedback/app_skeleton.dart';
import '../../../../core/theme/app_icons.dart';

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
    if (!failed) return _running(scheme, hasName ? name : null);
    return StepsLayout(
      title: "Couldn't get the results ready",
      body:
          '${hasName ? "$name's" : 'Your'} answers are saved. Check your '
          'connection and try again.',
      steps: [
        for (final s in PrepStep.values)
          StepRow(
            title: _title(s, hasName ? name : null),
            state: s.index < step.index
                ? StepStatus.done
                : s != step
                ? StepStatus.waiting
                : StepStatus.failed,
            doneNote: _doneNote(s),
          ),
      ],
      onRetry: onRetry,
    );
  }

  /// While it runs: the results screen's own layout with shimmer rows
  /// (deck slide "Calculating results"), so the results fill in in place.
  Widget _running(AppColorScheme scheme, String? name) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.space5,
              AppSpacing.space4,
              AppSpacing.space5,
              AppSpacing.space4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Questionnaire · '
                  '${DateFormat('d MMMM y').format(DateTime.now())}',
                  style: AppTypography.typeLabel.copyWith(
                    color: scheme.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.space1),
                Semantics(
                  header: true,
                  child: Text(
                    name == null ? 'Your results' : "$name's results",
                    style: AppTypography.typeTitle.copyWith(
                      color: scheme.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.space2),
                CalculatingResults(status: _status(step, name)),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.space5,
            AppSpacing.space2,
            AppSpacing.space5,
            0,
          ),
          child: AppButton.primary(
            label: 'Build the plan',
            trailingIcon: AppIcons.arrowRight,
            onPressed: null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space5,
            AppSpacing.space2,
            AppSpacing.space5,
            AppSpacing.space3,
          ),
          child: Text(
            "A snapshot of what you've seen at home, not a diagnosis.",
            textAlign: TextAlign.center,
            style: AppTypography.typeCaption.copyWith(
              color: scheme.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  static String _status(PrepStep s, String? name) => switch (s) {
    PrepStep.send =>
      name == null ? 'Saving your answers' : "Saving $name's answers",
    PrepStep.score =>
      name == null ? 'Working out the results' : "Working out $name's results",
    PrepStep.suggest => 'Choosing focus areas',
  };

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

/// Where one step of a [StepsLayout] list is.
enum StepStatus { done, running, failed, waiting }

/// One step: a mark, its title and a short note.
class StepRow extends ConsumerWidget {
  final String title;
  final StepStatus state;
  final String doneNote;

  /// Note while it runs; "Working on it" when null.
  final String? activeNote;

  /// Note while it waits; "Waiting" when null.
  final String? waitingNote;

  const StepRow({
    super.key,
    required this.title,
    required this.state,
    required this.doneNote,
    this.activeNote,
    this.waitingNote,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final error = AppColors.statusFor(AppColors.error, isDark: isDark);
    final waiting = state == StepStatus.waiting;
    final note = switch (state) {
      StepStatus.done => doneNote,
      StepStatus.running => activeNote ?? 'Working on it',
      StepStatus.failed => "Couldn't finish this step",
      StepStatus.waiting => waitingNote ?? 'Waiting',
    };
    final Widget mark = switch (state) {
      StepStatus.done => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: scheme.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(AppIcons.check, size: 18, color: scheme.onPrimary),
      ),
      StepStatus.running => SizedBox(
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
      StepStatus.failed => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(AppIcons.exclamationMark, size: 16, color: error),
      ),
      StepStatus.waiting => Container(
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
                      color: state == StepStatus.failed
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

/// Shimmer rows while the results load: three, two and two rows, as in
/// the deck.
class CalculatingResults extends ConsumerWidget {
  /// The line beside the spinner, e.g. "Working out Maya's results".
  final String status;

  const CalculatingResults({super.key, required this.status});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    Widget card(int count) => Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: scheme.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.space4),
              child: Row(
                children: [
                  const AppSkeleton(
                    width: 28,
                    height: 28,
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                  const SizedBox(width: AppSpacing.space3),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppSkeleton(width: 120, height: 12),
                        SizedBox(height: 8),
                        AppSkeleton(width: 160, height: 10),
                      ],
                    ),
                  ),
                  const AppSkeleton(width: 52, height: 18),
                ],
              ),
            ),
        ],
      ),
    );
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.space2),
              Expanded(
                child: Text(
                  status,
                  style: AppTypography.typeBody.copyWith(
                    color: scheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space4),
          const AppSkeleton(width: 140, height: 14),
          const SizedBox(height: AppSpacing.space2),
          card(3),
          const SizedBox(height: AppSpacing.space5),
          const AppSkeleton(width: 100, height: 14),
          const SizedBox(height: AppSpacing.space2),
          card(2),
          const SizedBox(height: AppSpacing.space5),
          const AppSkeleton(width: 80, height: 14),
          const SizedBox(height: AppSpacing.space2),
          card(2),
        ],
      ),
    );
  }
}

/// Plant mark, title, line under it and a card of steps, with Try again
/// (and Get help) when a step failed. Used while the results get ready
/// (FT-039) and while the plan is built (FT-034).
class StepsLayout extends ConsumerWidget {
  final String title;
  final String body;
  final List<StepRow> steps;

  /// Shown as Try again when set.
  final VoidCallback? onRetry;

  /// Shown as Get help under Try again when set.
  final VoidCallback? onHelp;

  /// Pinned under the content, e.g. the privacy line.
  final Widget? footer;

  const StepsLayout({
    super.key,
    required this.title,
    required this.body,
    required this.steps,
    this.onRetry,
    this.onHelp,
    this.footer,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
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
                    child: Icon(
                      AppIcons.flowerLotus,
                      size: 56,
                      color: scheme.primary,
                    ),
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
                  style: AppTypography.typeBody.copyWith(
                    color: scheme.textSecondary,
                  ),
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
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: scheme.border),
                        steps[i],
                      ],
                    ],
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: AppSpacing.space5),
                  AppButton.primary(
                    label: 'Try again',
                    icon: AppIcons.arrowClockwise,
                    onPressed: onRetry,
                  ),
                ],
                if (onHelp != null) ...[
                  const SizedBox(height: AppSpacing.space2),
                  AppButton.tertiary(label: 'Get help', onPressed: onHelp),
                ],
              ],
            ),
          ),
        ),
        if (footer != null) footer!,
      ],
    );
  }
}
