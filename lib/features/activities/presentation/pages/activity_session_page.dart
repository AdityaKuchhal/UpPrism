import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../assessment/domain/results_sections.dart';
import '../../../dashboard/data/dashboard_repository.dart';
import '../../../dashboard/presentation/pages/dashboard_page.dart'
    show domainIcon;
import '../../data/activity_repository.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/feedback/app_skeleton.dart';

/// The step a session was on, kept on the device so an interrupted session
/// opens where it left off (FT-044).
class SessionStepStore {
  static String _key(String sessionId) => 'activity_session_step_$sessionId';

  static Future<int> read(String sessionId) async =>
      (await SharedPreferences.getInstance()).getInt(_key(sessionId)) ?? 0;

  static Future<void> write(String sessionId, int step) async =>
      (await SharedPreferences.getInstance()).setInt(_key(sessionId), step);

  static String _secsKey(String sessionId) =>
      'activity_session_secs_$sessionId';

  /// Seconds spent on the steps so far. Counts only while the steps are on
  /// screen, so a session left open and resumed later doesn't count the gap.
  static Future<int> readSeconds(String sessionId) async =>
      (await SharedPreferences.getInstance()).getInt(_secsKey(sessionId)) ?? 0;

  static Future<void> writeSeconds(String sessionId, int seconds) async =>
      (await SharedPreferences.getInstance()).setInt(
        _secsKey(sessionId),
        seconds,
      );

  static Future<void> clear(String sessionId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(sessionId));
    await prefs.remove(_secsKey(sessionId));
  }
}

/// Splits "Title — detail" into a title and the instruction. Without a
/// dash the first sentence is the title and the rest the instruction; a
/// one-sentence step is all title, so every step has a heading.
({String title, String detail}) splitStep(String step) {
  final cut = step.indexOf(' — ');
  if (cut >= 0) {
    final detail = step.substring(cut + 3).trim();
    return (
      title: step.substring(0, cut).trim(),
      detail: detail.isEmpty
          ? ''
          : detail[0].toUpperCase() + detail.substring(1),
    );
  }
  // Every step gets a heading: the first sentence when the step has more
  // than one, otherwise the whole step.
  final sentence = RegExp(
    r'^(.+?[.!?])\s+(\S.*)$',
    dotAll: true,
  ).firstMatch(step.trim());
  if (sentence != null) {
    final head = sentence.group(1)!;
    return (
      title: head.endsWith('.') ? head.substring(0, head.length - 1) : head,
      detail: sentence.group(2)!.trim(),
    );
  }
  final whole = step.trim();
  return (
    title: whole.endsWith('.') ? whole.substring(0, whole.length - 1) : whole,
    detail: '',
  );
}

/// m:ss, or h:mm:ss past an hour.
String formatElapsed(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
}

/// Guided activity (FT-044): one step at a time with Back and Next, a
/// progress bar and the time spent on the steps. Finish only shows
/// on the last step. Leaving asks first and never completes the session.
class ActivitySessionPage extends ConsumerWidget {
  final String activityId;
  final String sessionId;
  final DateTime startedAt;

  const ActivitySessionPage({
    super.key,
    required this.activityId,
    required this.sessionId,
    required this.startedAt,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final activity = ref.watch(activityByIdProvider(activityId));
    return Scaffold(
      backgroundColor: scheme.background,
      body: switch (activity) {
        AsyncData(value: final a?) => _Run(
          activity: a,
          sessionId: sessionId,
          startedAt: startedAt,
        ),
        AsyncData() => _Message(
          text: "This activity isn't available",
          action: 'Back',
          onTap: () => _leave(context),
        ),
        AsyncError() => _Message(
          text: "Couldn't load this activity",
          action: 'Try again',
          onTap: () => ref.invalidate(activityByIdProvider(activityId)),
        ),
        _ => const _RunSkeleton(),
      },
    );
  }
}

void _leave(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(AppRoutes.home);
  }
}

class _Run extends ConsumerStatefulWidget {
  final Activity activity;
  final String sessionId;
  final DateTime startedAt;

  const _Run({
    required this.activity,
    required this.sessionId,
    required this.startedAt,
  });

  @override
  ConsumerState<_Run> createState() => _RunState();
}

class _RunState extends ConsumerState<_Run> with WidgetsBindingObserver {
  int _step = 0;
  bool _restored = false;
  Timer? _tick;

  /// Seconds on the steps: one per tick while the app is in front.
  int _secs = 0;
  bool _foreground = true;
  Duration get _elapsed => Duration(seconds: _secs);
  final _scroll = ScrollController();

  int get _count => widget.activity.steps.length;
  bool get _last => _step == _count - 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_foreground || _finishing) return;
      setState(() => _secs++);
      // Saved every few seconds too, in case the app is killed.
      if (_secs % 5 == 0) _save();
    });
    SessionStepStore.readSeconds(widget.sessionId).then((secs) {
      if (mounted) setState(() => _secs += secs);
    });
    SessionStepStore.read(widget.sessionId).then((step) {
      if (!mounted) return;
      setState(() {
        _step = step.clamp(0, _count - 1);
        _restored = true;
      });
    });
  }

  void _save() {
    if (_finished) return;
    SessionStepStore.writeSeconds(widget.sessionId, _elapsed.inSeconds);
  }

  /// Stops the clock while the app is in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final front = state == AppLifecycleState.resumed;
    if (front == _foreground) return;
    _foreground = front;
    if (!front) _save();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _save();
    _tick?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _go(int step) {
    setState(() => _step = step);
    SessionStepStore.write(widget.sessionId, step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  bool _finishing = false;
  bool _finished = false;

  /// Records Finish (FT-045), then shows the done screen in place of this
  /// one. On failure the session stays open on this step with a retry.
  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final done = await ref
          .read(activityRepositoryProvider)
          .completeSession(widget.sessionId, activeSeconds: _elapsed.inSeconds);
      _finished = true;
      await SessionStepStore.clear(widget.sessionId);
      ref.invalidate(dashboardHomeProvider);
      if (!mounted) return;
      context.pushReplacement(
        AppRoutes.activityCompletion(
          widget.activity.id,
          sessionId: done.sessionId,
          duration: done.duration,
        ),
      );
    } catch (e) {
      debugPrint('Finishing the activity failed: $e');
      if (!mounted) return;
      setState(() => _finishing = false);
      messenger.showSnackBar(
        SnackBar(
          content: const Text("Couldn't save. Check your connection."),
          action: SnackBarAction(label: 'Try again', onPressed: _finish),
        ),
      );
    }
  }

  Future<void> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave the activity?'),
        content: const Text(
          "It won't be marked as done. Start it again from the activity "
          'to pick up where you left off.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep going'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) _leave(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final a = widget.activity;
    final accent =
        AppColors.domainColorFor(
          ResultsSections.nameOf(a.domainCode),
          isDark: scheme.isDark,
        ) ??
        scheme.primary;
    final body = scheme.textBody;
    final step = splitStep(a.steps[_step]);
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.55],
            colors: [scheme.surfaceSoft, scheme.background],
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, top + 8, 20, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CircleButton(
                    icon: AppIcons.x,
                    label: 'Exit activity',
                    size: 44,
                    onTap: _confirmExit,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          a.title,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.typeCaption.copyWith(
                            color: scheme.textSecondary,
                          ),
                        ),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            'Step ${_step + 1} of $_count',
                            textAlign: TextAlign.center,
                            style: AppTypography.typeCardLabel.copyWith(
                              fontSize: 17,
                              height: 23 / 17,
                              letterSpacing: 0,
                              color: scheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _TimerChip(elapsed: _elapsed),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: _Progress(step: _step, count: _count),
            ),
            Expanded(
              child: Opacity(
                // No flash of step 1 before a restored step shows.
                opacity: _restored ? 1 : 0,
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  children: [
                    Center(
                      child: ExcludeSemantics(
                        child: Container(
                          width: 250,
                          height: 250,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              stops: const [0.45, 0.68],
                              colors: [
                                scheme.glow.withValues(
                                  alpha: scheme.isDark ? 0.18 : 0.45,
                                ),
                                scheme.glow.withValues(alpha: 0),
                              ],
                            ),
                          ),
                          child: Icon(
                            domainIcon(a.domainCode),
                            size: 110,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (step.title.isNotEmpty)
                      Semantics(
                        header: true,
                        child: Text(
                          step.title,
                          style: AppTypography.typeTitle.copyWith(
                            fontSize: 32,
                            height: 38 / 32,
                            letterSpacing: -0.025 * 32,
                            color: scheme.textPrimary,
                          ),
                        ),
                      ),
                    if (step.title.isNotEmpty && step.detail.isNotEmpty)
                      const SizedBox(height: 10),
                    if (step.detail.isNotEmpty)
                      Text(
                        step.detail,
                        style: AppTypography.typeBodyLarge.copyWith(
                          fontSize: 18,
                          height: 28 / 18,
                          color: body,
                        ),
                      ),
                    if (a.tipFor(_step) case final tip?) ...[
                      const SizedBox(height: 20),
                      _StepTip(text: tip, accent: accent),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 16),
              child: Row(
                children: [
                  _CircleButton(
                    icon: AppIcons.arrowLeft,
                    label: 'Previous step',
                    size: 58,
                    onTap: _step == 0 ? null : () => _go(_step - 1),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _last
                        ? AppButton.primary(
                            key: const ValueKey('finish'),
                            label: 'Finish activity',
                            trailingIcon: AppIcons.check,
                            isLoading: _finishing,
                            onPressed: _finish,
                          )
                        : AppButton.primary(
                            key: const ValueKey('next'),
                            label: 'Next step',
                            trailingIcon: AppIcons.arrowRight,
                            onPressed: () => _go(_step + 1),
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

/// Guided activity loading: header, progress bar, then the step card.
class _RunSkeleton extends StatelessWidget {
  const _RunSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading activity',
      child: const SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppSkeleton.circle(size: 44),
                  Spacer(),
                  AppSkeleton(width: 120, height: 14),
                  Spacer(),
                  AppSkeleton(
                    width: 64,
                    height: 32,
                    borderRadius: AppRadius.pillRadius,
                  ),
                ],
              ),
              SizedBox(height: 20),
              AppSkeleton(height: 6, borderRadius: AppRadius.pillRadius),
              SizedBox(height: 32),
              AppSkeleton(width: 90, height: 12),
              SizedBox(height: 14),
              AppSkeleton(width: 220, height: 24),
              SizedBox(height: 20),
              AppSkeletonLines(lines: 4, height: 14, gap: 10),
              Spacer(),
              AppSkeleton(height: 56, borderRadius: AppRadius.pillRadius),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends ConsumerWidget {
  final IconData icon;
  final String label;
  final double size;
  final VoidCallback? onTap;

  const _CircleButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: scheme.surface.withValues(alpha: scheme.isDark ? 1 : 0.85),
        shape: CircleBorder(side: BorderSide(color: scheme.fieldBorder)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: 22,
              color: enabled ? scheme.textPrimary : scheme.disabledText,
            ),
          ),
        ),
      ),
    );
  }
}

class _TimerChip extends ConsumerWidget {
  final Duration elapsed;
  const _TimerChip({required this.elapsed});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final text = formatElapsed(elapsed);
    return Semantics(
      label: 'Time so far $text',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(top: 5),
        constraints: const BoxConstraints(minHeight: 34),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: scheme.isDark ? 1 : 0.85),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: scheme.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.clock, size: 15, color: scheme.textSecondary),
            const SizedBox(width: 5),
            Text(
              text,
              style: AppTypography.typeCaptionStrong
                  .merge(AppTypography.tabular)
                  .copyWith(color: scheme.textBody),
            ),
          ],
        ),
      ),
    );
  }
}

/// One segment per step; done and current steps are filled.
class _Progress extends ConsumerWidget {
  final int step;
  final int count;
  const _Progress({required this.step, required this.count});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 6,
                decoration: BoxDecoration(
                  color: i <= step
                      ? scheme.primary
                      : scheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Message extends ConsumerWidget {
  final String text;
  final String action;
  final VoidCallback onTap;
  const _Message({
    required this.text,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTypography.typeSection.copyWith(
                color: scheme.textPrimary,
              ),
            ),
            const SizedBox(height: 20),
            AppButton.secondary(label: action, expand: false, onPressed: onTap),
          ],
        ),
      ),
    );
  }
}

/// The parent's explanation for a step (SCRUM-125): how to do it, what to
/// watch for and why it helps.
class _StepTip extends ConsumerWidget {
  final String text;
  final Color accent;

  const _StepTip({required this.text, required this.accent});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Container(
      key: const ValueKey('step-tip'),
      padding: const EdgeInsets.all(AppSpacing.space4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: scheme.isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              AppIcons.lightbulb,
              size: 20,
              color: scheme.textSecondary,
            ),
          ),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: Text(
              text,
              style: AppTypography.typeBody.copyWith(color: scheme.textBody),
            ),
          ),
        ],
      ),
    );
  }
}
