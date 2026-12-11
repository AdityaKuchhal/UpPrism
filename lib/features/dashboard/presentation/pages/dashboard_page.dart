import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/services/navigation_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/feedback/app_skeleton.dart';
import '../../../assessment/domain/results_sections.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/widgets/cards/raised_surface.dart';
import '../../../../core/widgets/cards/soft_glass.dart';
import '../../../auth/presentation/widgets/auth_layout.dart';
import '../../../onboarding/presentation/providers/onboarding_provider.dart';
import '../../data/dashboard_repository.dart';

/// The parent's first name for the greeting, empty when unknown.
final parentFirstNameProvider = Provider<String>((ref) {
  final full =
      ref.watch(authProvider).user?.userMetadata?['full_name'] as String?;
  return full?.trim().split(RegExp(r'\s+')).first ?? '';
});

/// Home (FT-041): what to do with the child today. Focus areas, the week,
/// Today's pick and the rest of today's activities, then what was done
/// recently. Pull down to refresh; it re-reads today's plan, it never
/// makes a second one.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _loadingChild = false;
  bool _childFailed = false;

  /// True once the page is scrolled; shows the status-bar fade.
  final _scrolled = ValueNotifier(false);

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (ref.read(childNotifierProvider) == null) _loadChild();
  }

  Future<void> _loadChild() async {
    setState(() {
      _loadingChild = true;
      _childFailed = false;
    });
    try {
      await NavigationService.loadActiveChildIfAny(ref);
    } catch (e) {
      debugPrint('Loading the child failed: $e');
      if (mounted) setState(() => _childFailed = true);
    }
    if (mounted) setState(() => _loadingChild = false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final child = ref.watch(childNotifierProvider);
    final Widget body;
    if (child == null) {
      body = _childFailed || !_loadingChild
          ? SafeArea(child: _HomeError(onRetry: _loadChild))
          : const SafeArea(child: _HomeLoading());
    } else {
      final home = ref.watch(dashboardHomeProvider(child.id));
      Future<void> refresh() => ref
          .refresh(dashboardHomeProvider(child.id).future)
          .then((_) {}, onError: (Object _) {}); // shown as the banner
      final loaded = home.valueOrNull;
      body = loaded != null
          ? _Home(
              home: loaded,
              offline: home.hasError,
              refreshing: home.isRefreshing,
              onRefresh: refresh,
            )
          : home.hasError
          ? SafeArea(child: _HomeError(onRetry: refresh))
          : const SafeArea(child: _HomeLoading());
    }
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: scheme.background,
      body: AuthBackground(
        child: Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.depth == 0) _scrolled.value = n.metrics.pixels > 4;
                return false;
              },
              child: body,
            ),
            // Fade under the status bar once scrolled, so content passing
            // under it doesn't clash with the clock and battery.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top + AppSpacing.space4,
              child: IgnorePointer(
                child: ValueListenableBuilder<bool>(
                  valueListenable: _scrolled,
                  builder: (context, scrolled, child) => AnimatedOpacity(
                    opacity: scrolled ? 1 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: child,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        // Solid behind the status bar, then soft over 16pt.
                        stops: [0, top / (top + AppSpacing.space4), 1],
                        colors: [
                          scheme.background,
                          scheme.background,
                          scheme.background.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Home extends ConsumerWidget {
  final DashboardHome home;
  final bool offline;
  final bool refreshing;
  final Future<void> Function() onRefresh;

  const _Home({
    required this.home,
    required this.offline,
    required this.refreshing,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final first = ref.watch(parentFirstNameProvider);
    final now = DateTime.now();
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    final pick = home.todaysPick;
    final others = [
      for (final a in home.today)
        if (!a.isTodaysPick) a,
    ];
    final today = DateUtils.dateOnly(home.day);
    final earlier = [
      for (final r in home.recent)
        if (DateUtils.dateOnly(r.completedAt.toLocal()).isBefore(today)) r,
    ];

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return RefreshIndicator(
      color: scheme.primary,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        // Clears the floating tab bar.
        padding: EdgeInsets.only(bottom: bottomInset + 112),
        children: [
          // Soft top panel from the top through Today's pick.
          Container(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.space5,
              MediaQuery.paddingOf(context).top,
              AppSpacing.space5,
              22,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: scheme.isDark
                    ? const [Color(0xFF162829), Color(0xFF1B3031)]
                    : const [Color(0xFFE5F4F0), Color(0xFFD9EFE8)],
              ),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(34),
              ),
              boxShadow: scheme.isDark ? null : AppShadows.elev3,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (offline) ...[
                  _OfflineBanner(onRetry: onRefresh, busy: refreshing),
                  const SizedBox(height: AppSpacing.space4),
                ],
                Text(
                  DateFormat('EEEE, d MMMM').format(home.day),
                  style: AppTypography.typeLabel.copyWith(
                    color: scheme.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.space1),
                Semantics(
                  header: true,
                  child: Text(
                    first.isEmpty ? greeting : '$greeting, $first',
                    style: AppTypography.typeTitle.copyWith(
                      color: scheme.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.space6),
                const _SectionTitle(title: 'Focus areas', action: 'Change'),
                const SizedBox(height: AppSpacing.space3),
                // Fixed-width columns: cap text growth so words don't
                // break mid-way at the largest sizes.
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: _FocusAreas(focus: home.focusAreas),
                ),
                const SizedBox(height: 18),
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: _WeekStrip(week: home.week, today: today),
                ),
                const SizedBox(height: 22),
                // Today's pick block: a faint teal rule above, no card.
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: scheme.primary.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: pick == null
                        ? _NoPlan(onRetry: onRefresh, busy: refreshing)
                        : _TodaysPick(activity: pick),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (others.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.space6),
                  _SectionTitle(
                    title: 'Also for today',
                    trailing: '${home.doneToday} of ${home.today.length} done',
                  ),
                  const SizedBox(height: 9),
                  _ActivityGrid(activities: others),
                ],
                if (earlier.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.space5),
                  const _SectionTitle(title: 'Recently done'),
                  const SizedBox(height: AppSpacing.space2),
                  _RecentList(recent: earlier, today: today),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon per domain, as in the deck's focus area tiles.
IconData domainIcon(String code) => switch (code) {
  'fine_motor' => Icons.back_hand_outlined,
  'gross_motor' => Icons.directions_run_rounded,
  'daily_living' => Icons.restaurant_rounded,
  'sensory' => Icons.touch_app_outlined,
  'attention_play' => Icons.toys_outlined,
  'cognitive' => Icons.lightbulb_outline_rounded,
  'social_emotional' => Icons.favorite_border_rounded,
  'communication' => Icons.chat_bubble_outline_rounded,
  _ => Icons.circle_outlined,
};

Color _domainColor(BuildContext context, AppColorScheme scheme, String code) =>
    AppColors.domainColorFor(
      ResultsSections.nameOf(code),
      isDark: Theme.of(context).brightness == Brightness.dark,
    ) ??
    scheme.primary;

class _SectionTitle extends ConsumerWidget {
  final String title;
  final String? trailing;

  /// Link on the right, e.g. Change. Shown disabled until it has a flow.
  final String? action;

  const _SectionTitle({required this.title, this.trailing, this.action});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Row(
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
        if (action != null)
          Semantics(
            button: true,
            enabled: false,
            label: '$action, coming soon',
            excludeSemantics: true,
            child: Text(
              action!,
              style: AppTypography.typeLabel.copyWith(
                color: scheme.primary.withValues(alpha: 0.5),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (trailing != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: scheme.border),
            ),
            child: Text(
              trailing!,
              style: AppTypography.typeCaption.copyWith(
                color: scheme.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

class _FocusAreas extends ConsumerWidget {
  final List<DashboardFocus> focus;

  const _FocusAreas({required this.focus});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return SoftGlass(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < focus.length; i++) ...[
              if (i > 0)
                VerticalDivider(
                  width: 1,
                  color: scheme.border.withValues(alpha: 0.5),
                ),
              Expanded(child: _FocusTile(focus: focus[i])),
            ],
          ],
        ),
      ),
    );
  }
}

class _FocusTile extends ConsumerWidget {
  final DashboardFocus focus;

  const _FocusTile({required this.focus});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final color = _domainColor(context, scheme, focus.domainCode);
    final name = ResultsSections.nameOf(focus.domainCode);
    final level = focus.displayLevel;
    return Semantics(
      label:
          'Focus area ${focus.rank}: $name'
          '${level == null ? '' : ', $level'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space2,
          vertical: AppSpacing.space4,
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(domainIcon(focus.domainCode), color: color, size: 22),
            ),
            const SizedBox(height: AppSpacing.space2),
            Text(
              name,
              textAlign: TextAlign.center,
              style: AppTypography.typeCardLabel.copyWith(
                color: scheme.textPrimary,
              ),
            ),
            if (level != null) ...[
              const SizedBox(height: AppSpacing.space1),
              _LevelDots(level: level),
            ],
          ],
        ),
      ),
    );
  }
}

class _LevelDots extends ConsumerWidget {
  final String level;

  const _LevelDots({required this.level});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final filled = switch (level) {
      'Consistent' => 3,
      'Building' => 2,
      _ => 1,
    };
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.space1,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < filled ? scheme.primary : null,
                  border: i < filled
                      ? null
                      : Border.all(color: scheme.primary, width: 1),
                ),
              ),
          ],
        ),
        Text(
          level,
          style: AppTypography.typeMicro.copyWith(color: scheme.primary),
        ),
      ],
    );
  }
}

class _WeekStrip extends ConsumerWidget {
  final List<(DateTime, int)> week;
  final DateTime today;

  const _WeekStrip({required this.week, required this.today});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Row(
      children: [
        for (final (day, done) in week)
          Expanded(
            child: Builder(
              builder: (context) {
                final isToday = DateUtils.isSameDay(day, today);
                final future = day.isAfter(today);
                final text = future ? scheme.disabledText : scheme.textPrimary;
                return Semantics(
                  label:
                      '${DateFormat('EEEE d').format(day)}'
                      '${isToday ? ', today' : ''}'
                      '${done > 0 ? ', $done done' : ''}',
                  excludeSemantics: true,
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    constraints: const BoxConstraints(minHeight: 70),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: AppSpacing.space2,
                    ),
                    decoration: BoxDecoration(
                      color: isToday ? scheme.surface : null,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: isToday
                            ? scheme.surface
                            : scheme.primary.withValues(alpha: 0.16),
                      ),
                      boxShadow: isToday && !scheme.isDark
                          ? AppShadows.elev2
                          : null,
                    ),
                    child: Column(
                      children: [
                        Text(
                          DateFormat('E').format(day).substring(0, 2),
                          style: AppTypography.typeCaption.copyWith(
                            color: isToday ? scheme.primary : text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${day.day}',
                          style: AppTypography.typeNumeral.copyWith(
                            color: text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: done > 0 || isToday ? scheme.primary : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _TodaysPick extends ConsumerWidget {
  final DashboardActivity activity;

  const _TodaysPick({required this.activity});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final color = _domainColor(context, scheme, activity.domainCode);
    final domain = ResultsSections.nameOf(activity.domainCode);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Today's pick · $domain",
                style: AppTypography.typeLabel.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.space1),
              Text(
                activity.title,
                style: AppTypography.typeFeature.copyWith(
                  color: scheme.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.space4),
              if (activity.done)
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.space2),
                    Text(
                      'Done today',
                      style: AppTypography.typeLabel.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                )
              else
                _StartPill(
                  label: 'Start · ${activity.durationMinutes} min',
                  onTap: () =>
                      context.push(AppRoutes.activity(activity.activityId)),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.space3),
        ExcludeSemantics(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(
              domainIcon(activity.domainCode),
              color: color,
              size: 34,
            ),
          ),
        ),
      ],
    );
  }
}

/// Today's pick Start: a 40pt raised pill sized to its label.
class _StartPill extends ConsumerWidget {
  final String label;
  final VoidCallback onTap;

  const _StartPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(activeColorSchemeProvider).onPrimary;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Align(
        alignment: Alignment.centerLeft,
        child: RaisedSurface(
          shadows: AppShadows.raisedMd,
          child: Material(
            color: Colors.transparent,
            borderRadius: AppRadius.pillRadius,
            child: InkWell(
              borderRadius: AppRadius.pillRadius,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 16, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_arrow_rounded, size: 20, color: on),
                      const SizedBox(width: AppSpacing.space2),
                      Flexible(
                        child: Text(
                          label,
                          style: AppTypography.typeLabel.copyWith(
                            color: on,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opaque white card with a soft ink shadow (elev-1), for content on the
/// plain background below the panel.
BoxDecoration _whiteCard(AppColorScheme scheme) => BoxDecoration(
  color: scheme.surface,
  borderRadius: BorderRadius.circular(AppRadius.xl),
  border: Border.all(
    color: scheme.isDark ? scheme.border : const Color(0xFFE1EEEA),
  ),
  boxShadow: scheme.isDark ? null : AppShadows.elev1,
);

class _ActivityGrid extends StatelessWidget {
  final List<DashboardActivity> activities;

  const _ActivityGrid({required this.activities});

  @override
  Widget build(BuildContext context) {
    // At large text two columns are too narrow and titles break mid-word,
    // so the cards stack one per row.
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < activities.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.space3),
            // Bounded height for the Spacer inside the card.
            IntrinsicHeight(child: _ActivityCard(activity: activities[i])),
          ],
        ],
      );
    }
    // Two per row; both cards in a row take the taller one's height.
    return Column(
      children: [
        for (var i = 0; i < activities.length; i += 2) ...[
          if (i > 0) const SizedBox(height: AppSpacing.space3),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _ActivityCard(activity: activities[i])),
                const SizedBox(width: AppSpacing.space3),
                Expanded(
                  child: i + 1 < activities.length
                      ? _ActivityCard(activity: activities[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ActivityCard extends ConsumerWidget {
  final DashboardActivity activity;

  const _ActivityCard({required this.activity});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final done = activity.done;
    final color = done
        ? scheme.onPrimary
        : _domainColor(context, scheme, activity.domainCode);
    final text = done ? scheme.onPrimary : scheme.textPrimary;
    final sub = done ? scheme.onPrimary : scheme.textSecondary;
    final domain = ResultsSections.nameOf(activity.domainCode);
    final card = Semantics(
      button: true,
      label:
          '$domain: ${activity.title}, '
          '${done ? 'done' : '${activity.durationMinutes} minutes'}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: () => context.push(AppRoutes.activity(activity.activityId)),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        domain,
                        style: AppTypography.typeCaption.copyWith(
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      domainIcon(activity.domainCode),
                      size: 20,
                      color: color,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.space2),
                Text(
                  activity.title,
                  style: AppTypography.typeCardTitle.copyWith(color: text),
                ),
                // Keeps the duration row on the bottom edge when the
                // card is stretched to match its neighbour.
                const Spacer(),
                const SizedBox(height: AppSpacing.space3),
                Divider(
                  height: 1,
                  color: done ? sub.withValues(alpha: 0.3) : scheme.border,
                ),
                const SizedBox(height: AppSpacing.space2),
                Row(
                  children: [
                    Icon(
                      done
                          ? Icons.check_circle_rounded
                          : Icons.schedule_rounded,
                      size: 16,
                      color: sub,
                    ),
                    const SizedBox(width: AppSpacing.space1),
                    Text(
                      done ? 'Done' : '${activity.durationMinutes} min',
                      style: AppTypography.typeCaption.copyWith(color: sub),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (done) {
      return RaisedSurface(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        shadows: AppShadows.raisedLg,
        borderColor: Colors.white.withValues(alpha: 0.08),
        child: card,
      );
    }
    return DecoratedBox(decoration: _whiteCard(scheme), child: card);
  }
}

class _RecentList extends ConsumerWidget {
  final List<DashboardCompletion> recent;
  final DateTime today;

  const _RecentList({required this.recent, required this.today});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    String when(DateTime t) {
      final d = DateUtils.dateOnly(t.toLocal());
      final days = today.difference(d).inDays;
      if (days == 1) return 'Yesterday';
      return DateFormat('EEEE, d MMMM').format(d);
    }

    return DecoratedBox(
      decoration: _whiteCard(scheme),
      child: Column(
        children: [
          for (var i = 0; i < recent.length; i++) ...[
            if (i > 0) Divider(height: 1, color: scheme.border),
            ListTile(
              leading: Icon(
                domainIcon(recent[i].domainCode),
                color: _domainColor(context, scheme, recent[i].domainCode),
              ),
              title: Text(
                recent[i].title,
                style: AppTypography.typeLabel.copyWith(
                  color: scheme.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${ResultsSections.nameOf(recent[i].domainCode)} · '
                '${when(recent[i].completedAt)}',
                style: AppTypography.typeCaption.copyWith(
                  color: scheme.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoPlan extends ConsumerWidget {
  final Future<void> Function() onRetry;
  final bool busy;

  const _NoPlan({required this.onRetry, required this.busy});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.space5),
      decoration: _whiteCard(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Today's activities aren't ready yet",
            style: AppTypography.typeCardTitle.copyWith(
              color: scheme.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.space2),
          Text(
            'Pull down or tap Try again in a moment.',
            style: AppTypography.typeBody.copyWith(color: scheme.textSecondary),
          ),
          const SizedBox(height: AppSpacing.space4),
          AppButton.secondary(
            label: 'Try again',
            isLoading: busy,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _OfflineBanner extends ConsumerWidget {
  final Future<void> Function() onRetry;
  final bool busy;

  const _OfflineBanner({required this.onRetry, required this.busy});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.space4,
          AppSpacing.space2,
          AppSpacing.space2,
          AppSpacing.space2,
        ),
        decoration: BoxDecoration(
          color: scheme.textPrimary,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, color: scheme.background, size: 20),
            const SizedBox(width: AppSpacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Couldn't refresh",
                    style: AppTypography.typeLabel.copyWith(
                      color: scheme.background,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Showing what was loaded last.',
                    style: AppTypography.typeCaption.copyWith(
                      color: scheme.background.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: busy ? null : onRetry,
              style: TextButton.styleFrom(foregroundColor: scheme.background),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeLoading extends StatelessWidget {
  const _HomeLoading();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading today',
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.space5),
        children: const [
          AppSkeleton(width: 140, height: 14),
          SizedBox(height: AppSpacing.space2),
          AppSkeleton(width: 220, height: 28),
          SizedBox(height: AppSpacing.space5),
          AppSkeleton(height: 120),
          SizedBox(height: AppSpacing.space4),
          AppSkeleton(height: 64),
          SizedBox(height: AppSpacing.space5),
          AppSkeleton(height: 160),
          SizedBox(height: AppSpacing.space5),
          AppSkeleton(height: 120),
        ],
      ),
    );
  }
}

class _HomeError extends ConsumerWidget {
  final Future<void> Function() onRetry;

  const _HomeError({required this.onRetry});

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
              "Couldn't load today",
              textAlign: TextAlign.center,
              style: AppTypography.typeTitle.copyWith(
                color: scheme.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.space2),
          Text(
            'Check your connection and try again.',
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
