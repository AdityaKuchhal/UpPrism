import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/services/navigation_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_back_button.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/cards/raised_surface.dart';
import '../../../auth/presentation/widgets/auth_layout.dart';
import '../../../auth/data/auth_gateway.dart';
import '../../../onboarding/data/child_repository.dart';
import '../../../onboarding/presentation/providers/onboarding_provider.dart';
import '../../data/assessment_repository.dart';
import '../../data/eligible_questions.dart';
import '../../domain/models/comm_slot_state.dart';
import '../../domain/models/question_model.dart';
import '../../domain/questionnaire_flow.dart';
import '../providers/questionnaire_provider.dart';
import '../widgets/assessment_intro_sheet.dart';

/// Where the parent left off, per child, so Close and the next launch
/// come back to the same question (FT-024). Answers move to the server
/// in FT-025/FT-026.
class QuestionnairePosition {
  static String _key(String childId) => 'questionnaireFlow:$childId';

  static Future<Map<String, dynamic>?> read(String childId) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key(childId));
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String childId, Map<String, dynamic> json) async =>
      (await SharedPreferences.getInstance())
          .setString(_key(childId), jsonEncode(json));
}

/// The questionnaire, one question per screen (FT-024, Frontend Spec v3
/// Questionnaire, V2 deck slide 3 "Question 1").
class QuestionnairePage extends ConsumerStatefulWidget {
  const QuestionnairePage({super.key});

  @override
  ConsumerState<QuestionnairePage> createState() => _QuestionnairePageState();
}

class _QuestionnairePageState extends ConsumerState<QuestionnairePage> {
  QuestionnaireFlow? _flow;
  String? _childId;
  String? _assessmentId;
  bool _failed = false;

  /// Set when Next is tapped with no answer; cleared by an answer.
  bool _nudge = false;

  /// Server saves run one after another, so a quick change of answer
  /// can't be overtaken by the older one.
  Future<void> _sync = Future.value();
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!await _maybeShowIntroSheet()) return;
    await _load();
  }

  /// "Before you start" (FT-021) until the parent taps Start for this
  /// child. Not now signs out; signing in again comes back here. False
  /// when the page is leaving.
  Future<bool> _maybeShowIntroSheet() async {
    // After a restored session the child may not be loaded yet.
    if (ref.read(childNotifierProvider) == null) {
      await NavigationService.loadActiveChildIfAny(ref);
    }
    if (!mounted) return false;
    final child = ref.read(childNotifierProvider);
    if (child == null) {
      setState(() => _failed = true);
      return false;
    }
    if (await AssessmentIntroSeen.get(child.id)) {
      // Start was tapped before: pick up that check-in.
      if (ref.read(activeAssessmentProvider) == null) {
        await beginCheckIn(ref, child.id);
      }
      return mounted;
    }
    if (!mounted) return false;
    final choice = await showAssessmentIntroSheet(
      context,
      childName: child.name,
      gender: ChildGender.fromValue(child.gender),
    );
    if (!mounted) return false;
    switch (choice) {
      case AssessmentIntroChoice.start:
        await AssessmentIntroSeen.set(child.id);
        await beginCheckIn(ref, child.id);
      case AssessmentIntroChoice.notNow:
        await _signOut();
        return false;
      case null:
        break;
    }
    return mounted;
  }

  Future<void> _load() async {
    final child = ref.read(childNotifierProvider);
    if (child == null) return;
    setState(() => _failed = false);
    try {
      final assessmentId = ref.read(activeAssessmentProvider)?.id;
      final set = await ref
          .read(questionBankRepositoryProvider)
          .eligibleQuestions(child.id, assessmentId: assessmentId);
      final saved = await QuestionnairePosition.read(child.id);
      final flow = saved != null && saved['assessment'] == assessmentId
          ? QuestionnaireFlow.fromJson(set, saved)
          : QuestionnaireFlow(set);
      if (!mounted) return;
      setState(() {
        _childId = child.id;
        _assessmentId = assessmentId;
        _flow = flow;
      });
    } catch (e) {
      debugPrint('Loading the questionnaire failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _save() async {
    final flow = _flow;
    final childId = _childId;
    if (flow == null || childId == null) return;
    await QuestionnairePosition.write(
      childId,
      {...flow.toJson(), 'assessment': _assessmentId},
    );
  }

  void _answer(int score) {
    final flow = _flow!;
    final questionId = flow.question.id;
    setState(() {
      flow.answer(score);
      _nudge = false;
    });
    _save();
    _saveToServer(questionId, score);
  }

  /// Sends the answer as it is tapped (FT-025). It never holds up Next;
  /// the answer is already kept on the device if this fails. The Saved
  /// label and retry are FT-026.
  void _saveToServer(String questionId, int score) {
    final assessmentId = _assessmentId;
    if (assessmentId == null) return;
    final repo = ref.read(assessmentRepositoryProvider);
    _sync = _sync.then((_) async {
      try {
        await repo.saveResponse(
          assessmentId: assessmentId,
          questionId: questionId,
          score: score,
        );
      } catch (e) {
        debugPrint('Saving the answer failed: $e');
      }
    });
  }

  void _blockedNext() {
    HapticFeedback.selectionClick();
    setState(() => _nudge = true);
  }

  void _next() {
    final flow = _flow!;
    if (flow.isLastQuestion) {
      _finish();
      return;
    }
    setState(flow.next);
    _save();
  }

  void _back() {
    setState(_flow!.back);
    _save();
  }

  /// Close: the answers are already kept, so leaving is always safe. The
  /// app has nowhere else to go until the first check-in is done, so this
  /// signs out like Not now, and signing in again resumes here.
  Future<void> _close() async {
    await _save();
    await _signOut();
  }

  Future<void> _signOut() async {
    await ref.read(authGatewayProvider).signOut();
    if (mounted) context.go(AppRoutes.signIn);
  }

  Future<void> _finish() async {
    final flow = _flow!;
    final missing = flow.firstIncompleteSlot;
    if (missing != null) {
      // Never finish with a gap: take the parent to the first one.
      setState(() => flow.goToSlot(missing));
      await _save();
      return;
    }
    setState(() => _finishing = true);
    final notifier = ref.read(questionnaireNotifierProvider.notifier)
      ..resetQuestionnaire();
    final child = ref.read(childNotifierProvider);
    final ageGroup = child == null
        ? '1-2'
        : (child.ageGroup.isNotEmpty ? child.ageGroup : child.ageGroupFromBirthDate);
    final labels = [for (final o in flow.set.answerOptions) o.label];

    // Hand the answers to the existing results step, keyed by question
    // key as before.
    final regular = <QuestionModel>[];
    final comm = <CommSlotState>[];
    for (final slot in flow.set.slots) {
      final domain = QuestionnaireFlow.domains
          .firstWhere((d) => d.code == slot.domainCode)
          .name;
      if (slot.domainCode == 'communication') {
        var state = CommSlotState.initial(
          slotIndex: comm.length,
          chain: [
            for (final s in slot.steps) CommQuestionNode(
                id: s.key,
                text: _fill(s.prompt, child?.name, ChildGender.fromValue(child?.gender)),
              ),
          ],
        );
        for (var i = 0; i < slot.steps.length; i++) {
          final score = flow.answers[slot.steps[i].id];
          if (score != null) state = state.withScore(i, score);
        }
        comm.add(state);
      } else {
        final q = slot.primary;
        regular.add(QuestionModel(
          id: q.key,
          domain: domain,
          ageGroup: ageGroup,
          questionNumber: q.sortOrder,
          questionText:
              _fill(q.prompt, child?.name, ChildGender.fromValue(child?.gender)),
          options: labels,
        ));
        notifier.answerQuestion(q.key, flow.answers[q.id]!);
      }
    }
    notifier.syncCommSlots(comm);
    try {
      await notifier.completeAssessment(
        regularQuestions: regular,
        commSlots: comm,
      );
      if (mounted) context.go(AppRoutes.onboardingAssessmentAnalyzing);
    } catch (e) {
      debugPrint('Finishing the questionnaire failed: $e');
      if (!mounted) return;
      setState(() => _finishing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Something went wrong on our side. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final flow = _flow;
    final child = ref.watch(childNotifierProvider);
    return Scaffold(
      backgroundColor: scheme.background,
      body: AuthBackground(
        child: SafeArea(
        child: flow != null
            ? _QuestionScreen(
                flow: flow,
                childName: child?.name,
                childAge: child == null
                    ? null
                    : ChildAge.of(child.dateOfBirth, DateTime.now()),
                gender: ChildGender.fromValue(child?.gender),
                finishing: _finishing,
                onClose: _close,
                onAnswer: _answer,
                onBack: _back,
                onNext: _next,
                nudge: _nudge,
                onBlockedNext: _blockedNext,
              )
            : _failed
                ? _LoadFailed(onRetry: _load, onClose: _signOut)
                : const Center(child: CircularProgressIndicator()),
        ),
      ),
    );
  }
}

class _LoadFailed extends ConsumerWidget {
  final VoidCallback onRetry;
  final VoidCallback onClose;
  const _LoadFailed({required this.onRetry, required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "We couldn't load this question. Please try again.",
            textAlign: TextAlign.center,
            style: AppTypography.typeBody.copyWith(color: scheme.textPrimary),
          ),
          const SizedBox(height: AppSpacing.space4),
          AppButton.primary(label: 'Try again', onPressed: onRetry),
          const SizedBox(height: AppSpacing.space2),
          AppButton.tertiary(label: 'Sign out', expand: true, onPressed: onClose),
        ],
      ),
    );
  }
}

class _QuestionScreen extends ConsumerWidget {
  final QuestionnaireFlow flow;
  final String? childName;
  final ChildAge? childAge;
  final ChildGender? gender;
  final bool finishing;
  final VoidCallback onClose;
  final ValueChanged<int> onAnswer;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final bool nudge;
  final VoidCallback onBlockedNext;

  const _QuestionScreen({
    required this.flow,
    required this.childName,
    required this.childAge,
    required this.gender,
    required this.finishing,
    required this.onClose,
    required this.onAnswer,
    required this.onBack,
    required this.onNext,
    required this.nudge,
    required this.onBlockedNext,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final caption = AppTypography.typeCaption.copyWith(
      color: scheme.textSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final progressLine = 'Question ${flow.questionNumber} of ${flow.total}'
        '${flow.isSimplerStep ? ' · simpler step' : ''}';
    final minutes = flow.minutesLeft;
    final nextLabel = flow.isLastQuestion
        ? 'Finish'
        : flow.isLastInDomain
            ? 'Next domain'
            : 'Next question';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: Close, domain, 8 segments, question count, time left.
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space4,
            AppSpacing.space2,
            AppSpacing.space4,
            0,
          ),
          child: Row(
            children: [
              AppBackButton(
                onPressed: finishing ? null : onClose,
                icon: Icons.close_rounded,
                semanticLabel: 'Close, your answers are kept',
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Column(
                    children: [
                      Text(
                        'DOMAIN ${flow.domainIndex + 1} OF '
                        '${QuestionnaireFlow.domains.length}',
                        textAlign: TextAlign.center,
                        style: AppTypography.typeOverline.copyWith(
                          color: scheme.textSecondary,
                        ),
                      ),
                      Text(
                        flow.domain.name,
                        textAlign: TextAlign.center,
                        style: AppTypography.typeCardTitle.copyWith(
                          color: scheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Keeps the title centred; the Saved label lands here (FT-026).
              const SizedBox(width: 44),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space5,
            AppSpacing.space3,
            AppSpacing.space5,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DomainSegments(progress: flow.domainProgress),
              const SizedBox(height: AppSpacing.space2),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: AppSpacing.space3,
                children: [
                  Text(progressLine, style: caption),
                  if (minutes > 0)
                    Text(
                      minutes == 1
                          ? 'About 1 minute left'
                          : 'About $minutes minutes left',
                      style: caption,
                    ),
                ],
              ),
            ],
          ),
        ),
        // The question scrolls; the header and the bottom bar never do,
        // so large text can't push progress or Next off screen.
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.space5,
              AppSpacing.space5,
              AppSpacing.space5,
              AppSpacing.space4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AgeLine(
                  band: _bandLabel(flow.set.ageMonths),
                  child: childName == null || childAge == null
                      ? null
                      : '$childName is ${childAge!.label}',
                ),
                const SizedBox(height: AppSpacing.space2),
                Text(
                  _fill(flow.question.prompt, childName, gender),
                  style: AppTypography.typeTitle.copyWith(
                    color: scheme.textPrimary,
                  ),
                ),
                if (flow.question.helperText case final helper?) ...[
                  const SizedBox(height: AppSpacing.space3),
                  // Helper note: 2 px rule in the domain colour (deck slide 3).
                  Container(
                    padding: const EdgeInsets.only(left: AppSpacing.space3),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: AppColors.domainColorFor(
                                flow.domain.name,
                                isDark: Theme.of(context).brightness ==
                                    Brightness.dark,
                              ) ??
                              scheme.primary,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      _fill(helper, childName, gender),
                      style: AppTypography.typeBody.copyWith(
                        color: scheme.textSecondary,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.space5),
                for (final option in flow.set.answerOptions) ...[
                  _AnswerRow(
                    option: option,
                    description: _description(option.score),
                    selected: flow.selected == option.score,
                    onTap: finishing ? null : () => onAnswer(option.score),
                  ),
                  const SizedBox(height: AppSpacing.space3),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _showAnswerHelp(context, scheme),
                    icon: const Icon(Icons.help_outline_rounded, size: 20),
                    label: Text(
                      'Not sure which to pick?',
                      style: AppTypography.typeLabel.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.primary,
                      minimumSize: const Size(44, 44),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (nudge && !flow.canGoNext)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.space5,
              AppSpacing.space2,
              AppSpacing.space5,
              0,
            ),
            child: Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 20, color: scheme.primary),
                  const SizedBox(width: AppSpacing.space2),
                  Expanded(
                    child: Text(
                      'Pick an answer to continue',
                      style: AppTypography.typeLabel.copyWith(
                        color: scheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.space4,
            AppSpacing.space2,
            AppSpacing.space5,
            AppSpacing.space3,
          ),
          child: Row(
            children: [
              AppBackButton(
                size: 52,
                onPressed: flow.canGoBack && !finishing ? onBack : null,
              ),
              const SizedBox(width: AppSpacing.space3),
              Expanded(
                // Pale until an answer is picked; a tap then says why
                // instead of doing nothing.
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: flow.canGoNext || finishing ? null : onBlockedNext,
                  // The pale button still claims taps, so let them through.
                  child: IgnorePointer(
                    ignoring: !flow.canGoNext && !finishing,
                    child: AppButton.primary(
                      label: nextLabel,
                      trailingIcon: Icons.arrow_forward_rounded,
                      isLoading: finishing,
                      onPressed: flow.canGoNext && !finishing ? onNext : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// "2 to 3" for the bank's age band.
  static String _bandLabel(int ageMonths) {
    final start = (ageMonths ~/ 12).clamp(1, 4);
    return '$start to ${start + 1}';
  }

  void _showAnswerHelp(BuildContext context, AppColorScheme scheme) {
    final name = childName ?? 'your child';
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: scheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Not sure which to pick?',
                style: AppTypography.typeFeature.copyWith(
                  color: scheme.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.space2),
              Text(
                "Think about the last few weeks. Pick what you've seen $name "
                "do most often. There are no wrong answers, and you can "
                'change it later.',
                style: AppTypography.typeBody.copyWith(
                  color: scheme.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.space4),
              for (final option in flow.set.answerOptions)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.space3),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${option.label}: ',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: _description(option.score)),
                      ],
                    ),
                    style: AppTypography.typeBody.copyWith(
                      color: scheme.textPrimary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _description(int score) {
    final pronoun = switch (gender) {
      ChildGender.girl => 'her',
      ChildGender.boy => 'his',
      _ => 'their',
    };
    return switch (score) {
      0 => "You haven't seen this yet",
      1 => 'Now and then, or with a little help',
      _ => 'Most days, on $pronoun own',
    };
  }
}

/// One segment per domain; each fills as its questions are answered.
class _DomainSegments extends ConsumerWidget {
  final List<double> progress;
  const _DomainSegments({required this.progress});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < progress.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: ClipRRect(
                borderRadius: AppRadius.pillRadius,
                child: SizedBox(
                  height: 4,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: scheme.border),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: progress[i],
                        child: ColoredBox(color: scheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AnswerRow extends ConsumerWidget {
  final AnswerOption option;
  final String description;
  final bool selected;
  final VoidCallback? onTap;

  const _AnswerRow({
    required this.option,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final fg = selected ? scheme.onPrimary : scheme.textPrimary;
    final filled = switch (option.score) {
      0 => 0,
      1 => 2,
      _ => 3,
    };
    final dotFill = selected
        ? scheme.onPrimary
        : scheme.textSecondary.withValues(alpha: 0.55);
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space4,
        vertical: AppSpacing.space4,
      ),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 11,
              height: 11,
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? dotFill : null,
                border: i < filled
                    ? null
                    : Border.all(color: dotFill, width: 1.2),
              ),
            ),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  option.label,
                  style: AppTypography.typeAnswer.copyWith(color: fg),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: AppTypography.typeLabel.copyWith(
                    color: selected
                        ? scheme.onPrimary.withValues(alpha: 0.9)
                        : scheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (selected) ...[
            const SizedBox(width: AppSpacing.space2),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.onPrimary,
              ),
              child: Icon(Icons.check_rounded, size: 18, color: scheme.primary),
            ),
          ],
        ],
      ),
    );
    const radius = BorderRadius.all(Radius.circular(AppRadius.lg + 4));
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '${option.label}. $description',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          child: selected
              ? RaisedSurface(
                  key: const ValueKey('on'),
                  borderRadius: radius,
                  child: content,
                )
              : DecoratedBox(
                  key: const ValueKey('off'),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: radius,
                    border: Border.all(color: scheme.border),
                  ),
                  child: content,
                ),
        ),
      ),
    );
  }
}

/// "For ages 2 to 3 · Maya is 2 years, 8 months".
class _AgeLine extends ConsumerWidget {
  final String band;
  final String? child;
  const _AgeLine({required this.band, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final style = AppTypography.typeLabel.copyWith(color: scheme.textSecondary);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1, right: AppSpacing.space2),
          child: Icon(
            Icons.person_outline_rounded,
            size: 18,
            color: scheme.textSecondary,
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'For ages '),
                TextSpan(
                  text: band,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: scheme.textPrimary,
                  ),
                ),
                if (child != null) TextSpan(text: ' · $child'),
              ],
            ),
            style: style,
          ),
        ),
      ],
    );
  }
}

/// The bank's prompt or helper note with the child's name and pronouns.
String _fill(String text, String? name, ChildGender? gender) =>
    fillQuestionText(
      text,
      name: (name == null || name.trim().isEmpty) ? 'your child' : name.trim(),
      their: switch (gender) {
        ChildGender.girl => 'her',
        ChildGender.boy => 'his',
        _ => 'their',
      },
      them: switch (gender) {
        ChildGender.girl => 'her',
        ChildGender.boy => 'him',
        _ => 'them',
      },
    );
