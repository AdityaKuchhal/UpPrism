import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/cards/raised_surface.dart';
import '../../../../core/widgets/feedback/app_skeleton.dart';
import '../../../auth/presentation/widgets/auth_layout.dart';
import '../../data/assessment_repository.dart';
import '../../domain/results_sections.dart';
import '../providers/priority_selection_provider.dart';
import '../widgets/stage_dots.dart';
import 'domain_detail_page.dart';

/// The three focus areas saved from the results screen (FT-034), by rank.
final chosenFocusAreasProvider = StateProvider<List<String>?>((ref) => null);

/// Results and focus areas in one screen (FT-031): the three suggested
/// focus areas, then Still building, then Strengths. The parent can drag
/// a domain from Still building onto a focus area to swap them, and goes
/// on with Build the plan.
class ResultsPage extends ConsumerStatefulWidget {
  const ResultsPage({super.key});

  @override
  ConsumerState<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends ConsumerState<ResultsPage> {
  AssessmentResults? _results;
  ResultsSections? _sections;
  bool _failed = false;
  bool _saving = false;
  bool _saveFailed = false;

  /// Focus slot a dragged domain is over, for the drop outline.
  int? _hoverSlot;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final results = await ref
          .read(assessmentRepositoryProvider)
          .latestResults();
      if (!mounted) return;
      if (results == null || results.domains.length != 8) {
        throw StateError('Results are not ready');
      }
      setState(() {
        _results = results;
        _sections = ResultsSections.suggested(results.domains);
      });
    } catch (e) {
      debugPrint('Loading the results failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _swap(int slot, String code) {
    setState(() {
      _sections = _sections!.swap(slot, code);
      _hoverSlot = null;
    });
  }

  /// Domain detail over the results; back returns to them as they were.
  void _open(DomainResult result) {
    final results = _results;
    final sections = _sections;
    if (results == null || sections == null) return;
    final slot = sections.focus.indexWhere(
      (r) => r.domainCode == result.domainCode,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DomainDetailPage(
          results: results,
          result: result,
          focusArea: slot < 0 ? null : slot + 1,
        ),
      ),
    );
  }

  /// Saves the three focus areas on the server (FT-034), then opens home.
  /// The onboarding guard checks the saved rows, so home stays shut until
  /// the save went through.
  Future<void> _buildPlan() async {
    final sections = _sections;
    final results = _results;
    if (sections == null || results == null || !sections.canBuildPlan) return;
    if (_saving) return;
    final domains = [for (final r in sections.focus) r.domainCode];
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      final saved = await ref
          .read(assessmentRepositoryProvider)
          .savePriorities(assessmentId: results.assessmentId, domains: domains);
      if (!mounted) return;
      ref.read(chosenFocusAreasProvider.notifier).state = saved;
      ref.read(prioritySelectionNotifierProvider.notifier).setPriorities(saved);
      context.go(AppRoutes.home);
    } catch (e) {
      debugPrint('Saving the focus areas failed: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final results = _results;
    final sections = _sections;
    final name = results?.childName?.trim();
    final hasName = name != null && name.isNotEmpty;

    return Scaffold(
      backgroundColor: scheme.background,
      body: AuthBackground(
        child: SafeArea(
          child: _failed
              ? _ResultsError(onRetry: _load)
              : Column(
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
                              results == null
                                  ? 'Questionnaire'
                                  : 'Questionnaire · '
                                        '${DateFormat('d MMMM y').format(results.submittedAt.toLocal())}',
                              style: AppTypography.typeLabel.copyWith(
                                color: scheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.space1),
                            Semantics(
                              header: true,
                              child: Text(
                                hasName ? "$name's results" : 'Your results',
                                style: AppTypography.typeTitle.copyWith(
                                  color: scheme.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.space2),
                            if (sections == null)
                              _Calculating(name: hasName ? "$name's" : 'the')
                            else ...[
                              Text(
                                'We suggest starting with the '
                                '${sections.focus.length} domains below.'
                                '${sections.stillBuilding.isEmpty ? '' : ' To '
                                          'change one, drag a domain from Still '
                                          'building onto it.'}',
                                style: AppTypography.typeBody.copyWith(
                                  color: scheme.textSecondary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.space4),
                              _SectionHeader(
                                title: 'Domains to focus on',
                                trailing:
                                    '${sections.focus.length} of ${sections.focus.length}',
                                swapping: 'Release to swap',
                                showSwapping: _hoverSlot != null,
                              ),
                              const SizedBox(height: AppSpacing.space2),
                              _FocusCard(
                                sections: sections,
                                hoverSlot: _hoverSlot,
                                onHover: (slot) =>
                                    setState(() => _hoverSlot = slot),
                                onSwap: _swap,
                                onOpen: _open,
                              ),
                              if (sections.stillBuilding.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.space5),
                                const _SectionHeader(title: 'Still building'),
                                const SizedBox(height: AppSpacing.space2),
                                _PlainCard(
                                  results: sections.stillBuilding,
                                  focus: sections.focus,
                                  draggable: true,
                                  onSwap: _swap,
                                  onOpen: _open,
                                  onDragEnd: () =>
                                      setState(() => _hoverSlot = null),
                                ),
                              ],
                              if (sections.strengths.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.space5),
                                const _SectionHeader(title: 'Strengths'),
                                const SizedBox(height: AppSpacing.space2),
                                _PlainCard(
                                  results: sections.strengths,
                                  focus: sections.focus,
                                  draggable: false,
                                  onOpen: _open,
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (_saveFailed)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.space5,
                          AppSpacing.space2,
                          AppSpacing.space5,
                          0,
                        ),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            "Couldn't save your focus areas. Check your "
                            'connection and try again.',
                            textAlign: TextAlign.center,
                            style: AppTypography.typeCaption.copyWith(
                              color: AppColors.statusFor(
                                AppColors.error,
                                isDark:
                                    Theme.of(context).brightness ==
                                    Brightness.dark,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.space5,
                        AppSpacing.space2,
                        AppSpacing.space5,
                        AppSpacing.space2,
                      ),
                      child: AppButton.primary(
                        label: 'Build the plan',
                        trailingIcon: Icons.arrow_forward_rounded,
                        isLoading: _saving,
                        onPressed: sections != null && sections.canBuildPlan
                            ? _buildPlan
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.space5,
                        0,
                        AppSpacing.space5,
                        AppSpacing.space3,
                      ),
                      child: Text(
                        "A snapshot of what you've seen at home, not a "
                        'diagnosis.',
                        textAlign: TextAlign.center,
                        style: AppTypography.typeCaption.copyWith(
                          color: scheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SectionHeader extends ConsumerWidget {
  final String title;
  final String? trailing;

  /// Shown in place of [trailing] while a domain is held over a focus
  /// area. Both take the same space so the rows under the finger don't
  /// move mid-drag.
  final String? swapping;
  final bool showSwapping;

  const _SectionHeader({
    required this.title,
    this.trailing,
    this.swapping,
    this.showSwapping = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: AppTypography.typeSection.copyWith(
                color: scheme.textPrimary,
              ),
            ),
          ),
        ),
        if (trailing != null)
          IndexedStack(
            alignment: Alignment.bottomRight,
            index: showSwapping && swapping != null ? 1 : 0,
            children: [
              for (final text in [trailing!, if (swapping != null) swapping!])
                Text(
                  text,
                  style: AppTypography.typeLabel.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// The three focus areas on the raised teal finish. Each row takes a
/// domain dropped from Still building.
class _FocusCard extends ConsumerWidget {
  final ResultsSections sections;
  final int? hoverSlot;
  final ValueChanged<int?> onHover;
  final void Function(int slot, String code) onSwap;
  final ValueChanged<DomainResult> onOpen;

  const _FocusCard({
    required this.sections,
    required this.hoverSlot,
    required this.onHover,
    required this.onSwap,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final radius = BorderRadius.circular(AppRadius.xl);
    final rows = <Widget>[];
    for (var i = 0; i < sections.focus.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(height: 1, color: scheme.onPrimary.withValues(alpha: 0.16)),
        );
      }
      final result = sections.focus[i];
      rows.add(
        DragTarget<String>(
          onWillAcceptWithDetails: (d) {
            final ok = sections.stillBuilding.any(
              (r) => r.domainCode == d.data,
            );
            if (ok) onHover(i);
            return ok;
          },
          onLeave: (_) => onHover(null),
          onAcceptWithDetails: (d) => onSwap(i, d.data),
          builder: (context, _, __) => _DashedOutline(
            visible: hoverSlot == i,
            color: scheme.onPrimary.withValues(alpha: 0.85),
            child: _ResultRow(
              result: result,
              onRaised: true,
              leading: _SlotNumber(number: i + 1),
              semanticsPrefix: 'Focus area ${i + 1}',
              onOpen: () => onOpen(result),
            ),
          ),
        ),
      );
    }
    return RaisedSurface(
      borderRadius: radius,
      child: ClipRRect(
        borderRadius: radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }
}

/// Still building or Strengths: plain rows with the domain's accent bar.
/// Still building rows can be dragged onto a focus area; strengths stay.
class _PlainCard extends ConsumerWidget {
  final List<DomainResult> results;
  final List<DomainResult> focus;
  final bool draggable;
  final void Function(int slot, String code)? onSwap;
  final VoidCallback? onDragEnd;
  final ValueChanged<DomainResult> onOpen;

  const _PlainCard({
    required this.results,
    required this.focus,
    required this.draggable,
    required this.onOpen,
    this.onSwap,
    this.onDragEnd,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final rows = <Widget>[];
    for (final result in results) {
      if (rows.isNotEmpty) rows.add(Divider(height: 1, color: scheme.border));
      final accent =
          AppColors.domainColorFor(
            ResultsSections.nameOf(result.domainCode),
            isDark: scheme.isDark,
          ) ??
          scheme.primary;
      Widget row(bool faded) => _ResultRow(
        result: result,
        onRaised: false,
        faded: faded,
        showHandle: draggable,
        onOpen: () => onOpen(result),
        leading: Container(
          width: 3,
          height: 28,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: faded ? 0.3 : 1),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        // A swap needs no dragging for screen reader users.
        swapActions: draggable && onSwap != null
            ? {
                for (var i = 0; i < focus.length; i++)
                  CustomSemanticsAction(
                    label:
                        'Swap with focus area ${i + 1}, '
                        '${ResultsSections.nameOf(focus[i].domainCode)}',
                  ): () =>
                      onSwap!(i, result.domainCode),
              }
            : null,
      );
      if (!draggable) {
        rows.add(row(false));
        continue;
      }
      rows.add(
        LayoutBuilder(
          builder: (context, constraints) => LongPressDraggable<String>(
            data: result.domainCode,
            delay: const Duration(milliseconds: 250),
            onDragEnd: (_) => onDragEnd?.call(),
            onDraggableCanceled: (_, __) => onDragEnd?.call(),
            feedback: _DragFeedback(
              width: constraints.maxWidth,
              child: row(false),
            ),
            childWhenDragging: row(true),
            child: row(false),
          ),
        ),
      );
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: scheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }
}

/// One domain: leading mark, name, short summary, stage dots and word,
/// and a drag handle where it can move.
class _ResultRow extends ConsumerWidget {
  final DomainResult result;
  final bool onRaised;
  final Widget leading;
  final bool faded;
  final bool showHandle;
  final String? semanticsPrefix;
  final Map<CustomSemanticsAction, VoidCallback>? swapActions;

  /// Opens domain detail (FT-032).
  final VoidCallback? onOpen;

  const _ResultRow({
    required this.result,
    required this.onRaised,
    required this.leading,
    this.faded = false,
    this.showHandle = true,
    this.semanticsPrefix,
    this.swapActions,
    this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final name = ResultsSections.nameOf(result.domainCode);
    final base = onRaised ? scheme.onPrimary : scheme.textPrimary;
    final soft = onRaised
        ? scheme.onPrimary.withValues(alpha: 0.82)
        : scheme.textSecondary;
    final stage = onRaised ? scheme.onPrimary : scheme.primary;
    final fade = faded ? 0.35 : 1.0;
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    final label = [
      if (semanticsPrefix != null) semanticsPrefix!,
      name,
      result.displayLevel,
      result.explanation,
    ].join('. ');

    return Semantics(
      label: label,
      hint: onOpen == null ? null : 'Opens details',
      button: onOpen != null,
      onTap: onOpen,
      excludeSemantics: true,
      customSemanticsActions: swapActions,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onOpen,
        child: Opacity(
          opacity: fade,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space4,
                vertical: AppSpacing.space3,
              ),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: AppSpacing.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: AppTypography.typeCardTitle.copyWith(
                            color: base,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _shortSummary(result.displayLevel),
                          style: AppTypography.typeLabel.copyWith(color: soft),
                        ),
                        // At large text sizes the stage moves under the name
                        // so the name keeps the row's width.
                        if (stacked) ...[
                          const SizedBox(height: AppSpacing.space1),
                          _Stage(
                            level: result.displayLevel,
                            color: stage,
                            inline: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!stacked) ...[
                    const SizedBox(width: AppSpacing.space2),
                    _Stage(level: result.displayLevel, color: stage),
                  ],
                  if (showHandle) ...[
                    const SizedBox(width: AppSpacing.space2),
                    Icon(Icons.drag_indicator_rounded, size: 22, color: soft),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One short line under a domain, as in the deck. The full sentence from
/// scoring is read out by screen readers and shown in domain detail.
String _shortSummary(String level) => switch (level) {
  'Consistent' => 'Shows up most days',
  'Building' => 'Showing up more often',
  _ => 'Just starting to show up',
};

/// Three dots and the stage word: Emerging ●○○, Building ●●○,
/// Consistent ●●●. Never colour alone.
class _Stage extends StatelessWidget {
  final String level;
  final Color color;

  /// Dots and word on one line, for the stacked large-text layout.
  final bool inline;

  const _Stage({required this.level, required this.color, this.inline = false});

  @override
  Widget build(BuildContext context) {
    final dots = StageDots(filled: StageDots.forLevel(level), color: color);
    final word = Text(
      level,
      style: AppTypography.typeLabel.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
      ),
    );
    if (inline) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          dots,
          const SizedBox(width: AppSpacing.space2),
          word,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [dots, const SizedBox(height: 3), word],
    );
  }
}

class _SlotNumber extends ConsumerWidget {
  final int number;

  const _SlotNumber({required this.number});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Container(
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      padding: const EdgeInsets.all(4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.onPrimary,
      ),
      child: Text(
        '$number',
        style: AppTypography.typeLabel.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The row lifted under the finger while dragging.
class _DragFeedback extends ConsumerWidget {
  final double width;
  final Widget child;

  const _DragFeedback({required this.width, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Material(
      type: MaterialType.transparency,
      child: Transform.rotate(
        angle: -0.02,
        child: Container(
          width: width,
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: scheme.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Dashed drop outline over a focus row while a domain hovers on it.
class _DashedOutline extends StatelessWidget {
  final bool visible;
  final Color color;
  final Widget child;

  const _DashedOutline({
    required this.visible,
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return child;
    return CustomPaint(foregroundPainter: _DashPainter(color), child: child);
  }
}

class _DashPainter extends CustomPainter {
  final Color color;

  _DashPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final rect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(4),
      const Radius.circular(AppRadius.lg),
    );
    final path = Path()..addRRect(rect);
    for (final ui.PathMetric m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Shimmer rows while the results load: three, two and two rows, as in
/// the deck.
class _Calculating extends ConsumerWidget {
  final String name;

  const _Calculating({required this.name});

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
                  'Working out $name results',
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

class _ResultsError extends ConsumerWidget {
  final VoidCallback onRetry;

  const _ResultsError({required this.onRetry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              "Couldn't load the results",
              textAlign: TextAlign.center,
              style: AppTypography.typeTitle.copyWith(
                color: scheme.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.space2),
          Text(
            'Your answers are saved. Check your connection and try again.',
            textAlign: TextAlign.center,
            style: AppTypography.typeBody.copyWith(color: scheme.textSecondary),
          ),
          const SizedBox(height: AppSpacing.space5),
          AppButton.primary(label: 'Try again', onPressed: onRetry),
        ],
      ),
    );
  }
}
