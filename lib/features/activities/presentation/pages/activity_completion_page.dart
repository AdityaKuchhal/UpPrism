import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/cards/raised_surface.dart';
import '../../../assessment/domain/results_sections.dart';
import '../../../dashboard/presentation/pages/dashboard_page.dart'
    show domainIcon;
import '../../../onboarding/presentation/providers/onboarding_provider.dart';
import '../../data/activity_repository.dart';

/// Shown once Finish is recorded (FT-045): what was done and for how long.
/// Engagement only, so no scores or progress figures. FT-046 adds the
/// feedback questions under the summary card.
class ActivityCompletionPage extends ConsumerWidget {
  final String activityId;
  final String? sessionId;
  final Duration? duration;

  const ActivityCompletionPage({
    super.key,
    required this.activityId,
    this.sessionId,
    this.duration,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final activity = ref.watch(activityByIdProvider(activityId)).valueOrNull;
    final childName = ref.watch(childNotifierProvider)?.name;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final body = scheme.isDark
        ? const Color(0xFFC9D6D4)
        : const Color(0xFF3E5656);
    final accent = activity == null
        ? scheme.primary
        : AppColors.domainColorFor(
                ResultsSections.nameOf(activity.domainCode),
                isDark: scheme.isDark,
              ) ??
              scheme.primary;
    void home() => context.go(AppRoutes.home);

    return PopScope(
      // Back goes home: the session is finished.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) home();
      },
      child: Scaffold(
        backgroundColor: scheme.background,
        body: ListView(
          padding: EdgeInsets.fromLTRB(20, top + 8, 20, bottom + 24),
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Semantics(
                button: true,
                label: 'Close',
                excludeSemantics: true,
                child: Material(
                  color: scheme.surface.withValues(
                    alpha: scheme.isDark ? 1 : 0.85,
                  ),
                  shape: CircleBorder(
                    side: BorderSide(
                      color: scheme.isDark
                          ? scheme.border
                          : const Color(0xFFD6E5E2),
                    ),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: home,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: scheme.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: ExcludeSemantics(
                child: SizedBox(
                  width: 210,
                  height: 210,
                  child: Stack(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            stops: const [0.45, 0.68],
                            colors: [
                              const Color(
                                0xFF99CABC,
                              ).withValues(alpha: scheme.isDark ? 0.18 : 0.45),
                              const Color(0xFF99CABC).withValues(alpha: 0),
                            ],
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          activity == null
                              ? Icons.check_rounded
                              : domainIcon(activity.domainCode),
                          size: 92,
                          color: accent,
                        ),
                      ),
                      Positioned(
                        right: 36,
                        bottom: 36,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: scheme.background,
                              width: 3,
                            ),
                          ),
                          child: RaisedSurface(
                            borderRadius: BorderRadius.circular(27),
                            shadows: AppShadows.raisedLg,
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: Icon(
                                Icons.check_rounded,
                                size: 24,
                                color: scheme.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            Semantics(
              header: true,
              child: Text(
                activity == null ? 'Activity done' : '${activity.title}, done',
                style: AppTypography.typeTitle.copyWith(
                  color: scheme.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              childName == null
                  ? 'Nice work today.'
                  : 'Nice work with $childName today.',
              style: AppTypography.typeBodyLarge.copyWith(color: body),
            ),
            if (activity != null) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  border: Border.all(
                    color: scheme.isDark
                        ? scheme.border
                        : const Color(0xFFE1EEEA),
                  ),
                  boxShadow: scheme.isDark ? null : AppShadows.elev3,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ResultsSections.nameOf(activity.domainCode),
                      style: AppTypography.typeMicro.copyWith(
                        color:
                            !scheme.isDark &&
                                activity.domainCode == 'communication'
                            ? const Color(0xFF4E4A8C)
                            : accent,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      activity.targetSkill,
                      style: AppTypography.typeNumeral.copyWith(
                        fontSize: 19,
                        letterSpacing: -0.01 * 19,
                        color: scheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      activity.benefits,
                      style: AppTypography.typeBody.copyWith(
                        fontSize: 14.5,
                        height: 21 / 14.5,
                        color: body,
                      ),
                    ),
                    if (duration != null) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 15,
                            color: scheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _minutes(duration!),
                            style: AppTypography.typeCaption.copyWith(
                              color: scheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 28),
            AppButton.primary(label: 'Back to home', onPressed: home),
          ],
        ),
      ),
    );
  }
}

/// "9 min", at least 1.
String _minutes(Duration d) {
  final m = (d.inSeconds / 60).round();
  return '${m < 1 ? 1 : m} min';
}
