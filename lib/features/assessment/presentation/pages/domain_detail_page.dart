import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/safety/guidance.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/cards/raised_surface.dart';
import '../../../../core/widgets/feedback/app_skeleton.dart';
import '../../../../core/widgets/feedback/guidance_note.dart';
import '../../data/assessment_repository.dart';
import '../../data/eligible_questions.dart';
import '../../domain/results_sections.dart';
import '../../domain/seen_skills.dart';
import '../widgets/stage_dots.dart';
import '../../../../core/theme/app_icons.dart';

/// One domain from the results (FT-032): its stage, the plain-language
/// summary scoring gave it and what the parent answered for it. Opened
/// from any section of the results screen; back returns to the results
/// as they were left.
class DomainDetailPage extends ConsumerStatefulWidget {
  final AssessmentResults results;
  final DomainResult result;

  /// Its focus area number (1 to 3), when it is one.
  final int? focusArea;

  const DomainDetailPage({
    super.key,
    required this.results,
    required this.result,
    this.focusArea,
  });

  @override
  ConsumerState<DomainDetailPage> createState() => _DomainDetailPageState();
}

class _DomainDetailPageState extends ConsumerState<DomainDetailPage> {
  List<SeenSkill>? _seen;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Reads the questions and answers of this check-in only. Never writes.
  Future<void> _load() async {
    setState(() {
      _failed = false;
      _seen = null;
    });
    final results = widget.results;
    try {
      final (questions, answers) = await (
        ref
            .read(questionBankRepositoryProvider)
            .eligibleQuestions(
              results.childId,
              assessmentId: results.assessmentId,
            ),
        ref.read(assessmentRepositoryProvider).responses(results.assessmentId),
      ).wait;
      if (!mounted) return;
      setState(
        () => _seen = seenSkills(
          questions: questions,
          answers: answers,
          domainCode: widget.result.domainCode,
        ),
      );
    } catch (e) {
      debugPrint('Loading the domain answers failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final results = widget.results;
    final name = results.childName?.trim();
    final hasName = name != null && name.isNotEmpty;
    final seen = _seen;
    final guidance = GuidanceRules.forDomain(
      widget.result,
      childName: results.childName,
    );

    return Scaffold(
      backgroundColor: scheme.background,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              backLabel: hasName ? "$name's results" : 'Your results',
              result: widget.result,
              focusArea: widget.focusArea,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.space5,
                AppSpacing.space5,
                AppSpacing.space5,
                AppSpacing.space6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      "What you've seen",
                      style: AppTypography.typeSection.copyWith(
                        color: scheme.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space2),
                  if (_failed)
                    _AnswersError(onRetry: _load)
                  else if (seen == null)
                    const _AnswersLoading()
                  else if (seen.isEmpty)
                    const _Note(
                      text: "The answers for this area aren't available.",
                    )
                  else
                    _SeenCard(
                      seen: seen,
                      fill: (t) => fillForChild(t, name, results.childGender),
                    ),
                  if (guidance != null) ...[
                    const SizedBox(height: AppSpacing.space4),
                    GuidanceNote(guidance: guidance),
                  ],
                  const SizedBox(height: AppSpacing.space5),
                  Text(
                    GuidanceCopy.domainFooter(
                      DateFormat('d MMMM')
                          .format(results.submittedAt.toLocal()),
                    ),
                    textAlign: TextAlign.center,
                    style: AppTypography.typeCaption.copyWith(
                      color: scheme.textSecondary,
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

/// The soft panel at the top: back, domain name, stage and focus chips and
/// the summary.
class _Header extends ConsumerWidget {
  final String backLabel;
  final DomainResult result;
  final int? focusArea;

  const _Header({
    required this.backLabel,
    required this.result,
    required this.focusArea,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Container(
      decoration: BoxDecoration(
        color: scheme.primaryTint,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(AppRadius.xl),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space5,
            AppSpacing.space3,
            AppSpacing.space5,
            AppSpacing.space5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Back to $backLabel',
                    excludeSemantics: true,
                    child: Material(
                      color: scheme.surface,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.of(context).maybePop(),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            AppIcons.arrowLeft,
                            color: scheme.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        backLabel,
                        textAlign: TextAlign.center,
                        style: AppTypography.typeLabel.copyWith(
                          color: scheme.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: AppSpacing.space4),
              Semantics(
                header: true,
                child: Text(
                  ResultsSections.nameOf(result.domainCode),
                  style: AppTypography.typeTitle.copyWith(
                    color: scheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.space3),
              Wrap(
                spacing: AppSpacing.space2,
                runSpacing: AppSpacing.space2,
                children: [
                  RaisedSurface(
                    glow: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.space3,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StageDots(
                          filled: StageDots.forLevel(result.displayLevel),
                          color: scheme.onPrimary,
                        ),
                        const SizedBox(width: AppSpacing.space2),
                        Text(
                          result.displayLevel,
                          style: AppTypography.typeLabel.copyWith(
                            color: scheme.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (focusArea != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space3,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: AppRadius.pillRadius,
                      ),
                      child: Text(
                        'Focus area $focusArea',
                        style: AppTypography.typeLabel.copyWith(
                          color: scheme.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.space3),
              Text(
                result.explanation,
                style: AppTypography.typeBody.copyWith(
                  color: scheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The answered questions, each with the answer as dots and a word.
class _SeenCard extends ConsumerWidget {
  final List<SeenSkill> seen;
  final String Function(String) fill;

  const _SeenCard({required this.seen, required this.fill});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    final rows = <Widget>[];
    for (final skill in seen) {
      if (rows.isNotEmpty) rows.add(Divider(height: 1, color: scheme.hairline));
      final prompt = fill(skill.prompt);
      final answer = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StageDots(
            filled: StageDots.forAnswer(skill.score),
            color: scheme.primary,
          ),
          const SizedBox(width: AppSpacing.space2),
          Text(
            skill.answer,
            style: AppTypography.typeLabel.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
      rows.add(
        Semantics(
          label: [
            prompt,
            skill.answer,
            if (skill.simplerStep) 'Simpler step, asked after Not yet',
          ].join('. '),
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.space4,
              vertical: AppSpacing.space3,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prompt,
                        style: AppTypography.typeBody.copyWith(
                          color: scheme.textPrimary,
                        ),
                      ),
                      if (skill.simplerStep) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Simpler step, asked after Not yet',
                          style: AppTypography.typeCaption.copyWith(
                            color: scheme.textSecondary,
                          ),
                        ),
                      ],
                      if (stacked) ...[
                        const SizedBox(height: AppSpacing.space1),
                        answer,
                      ],
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: AppSpacing.space3),
                  answer,
                ],
              ],
            ),
          ),
        ),
      );
    }
    return _Card(child: Column(children: rows));
  }
}

class _Card extends ConsumerWidget {
  final Widget child;

  const _Card({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: scheme.hairline),
      ),
      child: child,
    );
  }
}

class _AnswersLoading extends StatelessWidget {
  const _AnswersLoading();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading your answers',
    child: _Card(
      child: Column(
        children: [
          for (var i = 0; i < 4; i++)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.space4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppSkeleton(width: 180, height: 12),
                        SizedBox(height: 8),
                        AppSkeleton(width: 120, height: 12),
                      ],
                    ),
                  ),
                  AppSkeleton(width: 80, height: 14),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _Note extends ConsumerWidget {
  final String text;

  const _Note({required this.text});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return _Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space4),
        child: Text(
          text,
          style: AppTypography.typeBody.copyWith(color: scheme.textSecondary),
        ),
      ),
    );
  }
}

class _AnswersError extends ConsumerWidget {
  final VoidCallback onRetry;

  const _AnswersError({required this.onRetry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return _Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "Couldn't load your answers",
              style: AppTypography.typeCardTitle.copyWith(
                color: scheme.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.space1),
            Text(
              'Your results are saved. Check your connection and try again.',
              style: AppTypography.typeBody.copyWith(
                color: scheme.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.space3),
            AppButton.secondary(label: 'Try again', onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}
