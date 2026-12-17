import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/brand/brand_lockup.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../data/intro_seen_store.dart';
import '../../../../core/theme/app_icons.dart';

// ─────────────────────────────────────────────────────────────────────────────
// FT-010: Onboarding intro (3 slides) and welcome actions.
//
// Rebuilt from the approved App Flow V2 deck (Frontend Spec v3 §3.7 A):
// brand lockup top-left, Skip pill top-right (slides 1–2), a soft mint top
// panel holding one illustration or preview card, a three-dot pager, the
// headline and body, then a full-width raised Continue ("Get started" on
// slide 3), "I already have an account" and the trust line.
//
// Slide 3 is the welcome step: Get started opens Create account, "I already
// have an account" opens Sign in. Skip opens Create account. Leaving the
// intro any of these ways marks it seen, so later signed-out launches go
// straight to Sign in (see splashDestination).
//
// Copy rule: plain and calm — no diagnostic or treatment claims, and never
// daily or scheduled check-ins (daily wording is for activities only).
// ─────────────────────────────────────────────────────────────────────────────

/// The three slides' V2 copy, verbatim from the App Flow V2 deck.
class IntroCopy {
  IntroCopy._();

  static const slides = [
    (
      title: 'Support your child, one small step at a time',
      body: "One short questionnaire, then everyday activities picked for your child's age.",
    ),
    (
      title: 'See their strengths, then what to practise',
      body:
          'Answer the questionnaire at your own pace. Then choose 3 focus areas '
          'and get activities for each.',
    ),
    (
      title: "See how far you've come together",
      body: "Retake the questionnaire any time to see what's changed. It's all saved.",
    ),
  ];

  static const skip = 'Skip';
  static const next = 'Continue';
  static const getStarted = 'Get started';
  static const haveAccount = 'I already have an account';
  static const trustAges = 'Ages 1 to 5';
  static const trustPrivate = 'Private by default';
}

class IntroPage extends ConsumerStatefulWidget {
  const IntroPage({super.key});

  /// Dedicated clay illustration for slide 1 (seedling on a pebble inside a
  /// soft dome). Until the artwork is added at this path, the slide shows
  /// the UpPrism mark in the dome instead.
  static const seedlingAsset = 'assets/images/onboarding_seedling.png';

  @override
  ConsumerState<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends ConsumerState<IntroPage> {
  final _pageController = PageController();
  int _page = 0;

  static const _lastPage = 2;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _leaveTo(String route) {
    IntroSeenStore.markSeen();
    context.go(route);
  }

  void _onPrimary() {
    if (_page < _lastPage) {
      final duration = AppMotion.sheetOrNone(context);
      if (duration == Duration.zero) {
        _pageController.jumpToPage(_page + 1);
      } else {
        _pageController.nextPage(
          duration: duration,
          curve: AppMotion.sheetCurve,
        );
      }
    } else {
      _leaveTo(AppRoutes.signUp);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final isLast = _page == _lastPage;
    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: scheme.background,
      body: Column(
        children: [
          // ── Swipeable slides, with fixed header and pager on top ─────────
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // As in the V2 deck, the text sits directly above the
                // buttons and the top panel takes whatever height is left.
                // Reserve room for the longest copy (2-line headline,
                // 3-line body) at the current text size so the panel is the
                // same height on every slide; on short screens or at large
                // text the panel keeps a floor and the text scrolls.
                final scaler = MediaQuery.textScalerOf(context);
                final textReserve =
                    scaler.scale(36) * 2 +
                    AppSpacing.space3 +
                    scaler.scale(24) * 3 +
                    AppSpacing.space4;
                final panelHeight =
                    (constraints.maxHeight - _Slide.dotsSpace - textReserve)
                        .clamp(constraints.maxHeight * 0.4, topInset + 420);

                return Stack(
                  children: [
                    PageView.builder(
                      controller: _pageController,
                      itemCount: IntroCopy.slides.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (context, i) => _Slide(
                        index: i,
                        panelHeight: panelHeight,
                        topInset: topInset,
                      ),
                    ),
                    // Header: brand lockup and Skip (slides 1–2 only).
                    Positioned(
                      top: topInset + AppSpacing.space3,
                      left: AppSpacing.space5,
                      right: AppSpacing.space4,
                      // Fixed min height so the lockup doesn't jump when the
                      // Skip pill disappears on the last slide.
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: [
                            // The lockup shrinks (never wraps) if a large
                            // Skip pill needs the room on a narrow phone.
                            const Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: BrandLockup.inline(),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.space2),
                            if (!isLast)
                              _SkipPill(
                                onTap: () => _leaveTo(AppRoutes.signUp),
                              ),
                          ],
                        ),
                      ),
                    ),
                    // Pager dots, fixed just under the panel.
                    Positioned(
                      top: panelHeight + AppSpacing.space4,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: _PagerDots(
                          index: _page,
                          count: IntroCopy.slides.length,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // ── Actions ─────────────────────────────────────────────────────
          // Capped at half the screen and scrollable, so at 200% text on a
          // small phone the slide keeps room and nothing overflows.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.5,
            ),
            child: SingleChildScrollView(
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: AppSpacing.space4),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.space5,
                    AppSpacing.space4,
                    AppSpacing.space5,
                    0,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppButton.primary(
                        key: const ValueKey('intro-primary'),
                        label: isLast ? IntroCopy.getStarted : IntroCopy.next,
                        trailingIcon: AppIcons.arrowRight,
                        onPressed: _onPrimary,
                      ),
                      const SizedBox(height: AppSpacing.space2),
                      AppButton.tertiary(
                        label: IntroCopy.haveAccount,
                        expand: true,
                        onPressed: () => _leaveTo(AppRoutes.signIn),
                      ),
                      const SizedBox(height: AppSpacing.space1),
                      const _TrustLine(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── One slide: soft top panel + headline and body ───────────────────────────

class _Slide extends ConsumerWidget {
  final int index;
  final double panelHeight;
  final double topInset;

  /// Gap under the panel that holds the fixed pager dots.
  static const dotsSpace = AppSpacing.space10;

  const _Slide({
    required this.index,
    required this.panelHeight,
    required this.topInset,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final copy = IntroCopy.slides[index];

    // Room left for the header row inside the panel.
    // Header row (48) plus the deck's ~40pt gap above the visual.
    const headerSpace = 88.0;

    final visual = switch (index) {
      0 => const _SeedlingDome(),
      1 => const _StatCards(),
      _ => const _ProgressPreview(),
    };

    return Column(
      children: [
        // Soft mint gradient from the top, fading towards the background,
        // with a rounded bottom edge.
        Container(
          height: panelHeight,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                scheme.surfaceSoft,
                Color.lerp(scheme.surfaceSoft, scheme.background, 0.45)!,
              ],
            ),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(32),
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.space5,
            topInset + headerSpace,
            AppSpacing.space5,
            AppSpacing.space6,
          ),
          // Scale the visual down on short screens rather than clip it.
          child: Center(
            // The visual is an illustration with its own semantics label;
            // the headline and body below carry the meaning and do scale.
            // It keeps fixed text sizes and shrinks as a whole to fit.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: MediaQuery.withNoTextScaling(child: visual),
            ),
          ),
        ),
        // Space for the fixed pager dots.
        const SizedBox(height: dotsSpace),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.space6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      copy.title,
                      textAlign: TextAlign.center,
                      style: AppTypography.typeTitle.copyWith(
                        color: scheme.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space3),
                  Text(
                    copy.body,
                    textAlign: TextAlign.center,
                    style: AppTypography.typeBodyLarge.copyWith(
                      color: scheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space4),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Slide 1: clay seedling in a soft dome ───────────────────────────────────

class _SeedlingDome extends ConsumerWidget {
  const _SeedlingDome();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    const width = 240.0;
    const height = 260.0;

    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            // The soft dome: a translucent arch with a light rim that
            // fades out at the base instead of ending in a hard edge.
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Colors.transparent],
                stops: [0, 0.6, 1],
              ).createShader(rect),
              child: Container(
                width: width * 0.78,
                height: height * 0.86,
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(
                    alpha: scheme.isDark ? 0.10 : 0.45,
                  ),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(width * 0.39),
                  ),
                  border: Border.all(
                    color: scheme.surface.withValues(
                      alpha: scheme.isDark ? 0.16 : 0.85,
                    ),
                    width: 1.5,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.space4),
              child: Image.asset(
                IntroPage.seedlingAsset,
                width: width * 0.9,
                height: height * 0.8,
                fit: BoxFit.contain,
                // Until the clay artwork lands, show the mark in the dome.
                errorBuilder: (context, error, stack) => const Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.space12),
                  child: UpPrismMark(size: 132),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Slide 2: real product facts as stat cards (8, 40, 3) ────────────────────

class _StatCards extends StatelessWidget {
  const _StatCards();

  static const _facts = [
    (
      number: '8',
      title: 'Areas of development',
      detail: 'From talking to moving to daily routines',
    ),
    (
      number: '40',
      title: 'Simple questions',
      detail: 'Stop anytime, pick up where you left off',
    ),
    (
      number: '3',
      title: 'Focus areas you choose',
      detail: 'We suggest them, you decide',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '8 areas of development, 40 simple questions, 3 focus areas you choose',
      excludeSemantics: true,
      // Sizes measured from the V2 deck: 352pt block, 308pt cards,
      // 44pt stagger, 6pt between cards.
      child: SizedBox(
        width: 352,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _facts.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              // Staggered like the deck: the middle card sits further right.
              Padding(
                padding: EdgeInsets.only(
                  left: i == 1 ? 44 : 0,
                  right: i == 1 ? 0 : 44,
                ),
                child: _StatCard(
                  number: _facts[i].number,
                  title: _facts[i].title,
                  detail: _facts[i].detail,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCard extends ConsumerWidget {
  final String number;
  final String title;
  final String detail;

  const _StatCard({
    required this.number,
    required this.title,
    required this.detail,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.space5,
        vertical: AppSpacing.space4,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppRadius.xlRadius,
        boxShadow: AppShadows.elevation1(scheme.isDark),
        border: scheme.isDark ? AppShadows.darkElevationBorder() : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              number,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(
                        fontFamily: AppTypography.manrope,
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        height: 1,
                        letterSpacing: -0.02 * 40,
                      )
                      .merge(AppTypography.tabular)
                      .copyWith(color: scheme.primaryStrong),
            ),
          ),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: AppTypography.typeCardTitle.copyWith(
                    fontSize: 16.5,
                    height: 21 / 16.5,
                    color: scheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: AppTypography.typeLabel.copyWith(
                    fontSize: 13.5,
                    height: 18 / 13.5,
                    color: scheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Slide 3: progress preview (sample data, built as widgets) ───────────────

class _ProgressPreview extends ConsumerWidget {
  const _ProgressPreview();

  // Sample values only — the preview shows the vocabulary ("All 8 areas",
  // first vs latest), not any child's results.
  static const _domains = [
    'ATT',
    'COG',
    'DAL',
    'FIN',
    'GRS',
    'SEN',
    'SOC',
    'COM',
  ];
  static const _first = [0.62, 0.56, 0.60, 0.52, 0.70, 0.58, 0.62, 0.60];
  static const _latest = [0.80, 0.72, 0.68, 0.64, 0.88, 0.72, 0.82, 0.76];
  static const _monthly = [
    0.30,
    0.45,
    0.25,
    0.55,
    0.40,
    0.70,
    0.50,
    0.65,
    0.85,
    0.75,
    1.0,
    0.60,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final cardDecoration = BoxDecoration(
      color: scheme.surface,
      borderRadius: AppRadius.xlRadius,
      boxShadow: AppShadows.elevation1(scheme.isDark),
      border: scheme.isDark ? AppShadows.darkElevationBorder() : null,
    );
    final firstColor = scheme.accent.withValues(alpha: 0.45);
    final latestColor = scheme.primary;
    final caption = AppTypography.typeCaption.copyWith(
      color: scheme.textSecondary,
    );

    Widget legendDot(Color c, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: AppSpacing.space1),
        Text(label, style: caption),
      ],
    );

    return Semantics(
      label: 'Example progress chart across all 8 areas',
      excludeSemantics: true,
      child: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.space5),
              decoration: cardDecoration,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'All 8 areas',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.typeCardTitle.copyWith(
                            color: scheme.textPrimary,
                          ),
                        ),
                      ),
                      legendDot(firstColor, 'First'),
                      const SizedBox(width: AppSpacing.space3),
                      legendDot(latestColor, 'Latest'),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  SizedBox(
                    height: 120,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < _domains.length; i++)
                          _BarPair(
                            first: _first[i],
                            latest: _latest[i],
                            firstColor: firstColor,
                            latestColor: latestColor,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final d in _domains)
                        SizedBox(
                          width: 34,
                          child: Text(
                            d,
                            textAlign: TextAlign.center,
                            style: AppTypography.typeMicro.copyWith(
                              color: scheme.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.space6),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.space5),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space5,
                vertical: AppSpacing.space4,
              ),
              decoration: cardDecoration,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '18',
                          style: AppTypography.typeFeature
                              .merge(AppTypography.tabular)
                              .copyWith(color: scheme.primaryStrong),
                        ),
                        Text(
                          'activities this month',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: caption,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.space3),
                  SizedBox(
                    height: 36,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < _monthly.length; i++)
                          Container(
                            width: 6,
                            height: 36 * _monthly[i],
                            margin: const EdgeInsets.only(left: 3),
                            decoration: BoxDecoration(
                              color: i < 7 ? firstColor : latestColor,
                              borderRadius: AppRadius.pillRadius,
                            ),
                          ),
                      ],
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

class _BarPair extends StatelessWidget {
  final double first;
  final double latest;
  final Color firstColor;
  final Color latestColor;

  const _BarPair({
    required this.first,
    required this.latest,
    required this.firstColor,
    required this.latestColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 120,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            width: 22,
            height: 120 * first,
            decoration: BoxDecoration(
              color: firstColor,
              borderRadius: AppRadius.smRadius,
            ),
          ),
          Container(
            width: 14,
            height: 120 * latest,
            decoration: BoxDecoration(
              color: latestColor,
              borderRadius: AppRadius.smRadius,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Chrome ──────────────────────────────────────────────────────────────────

class _SkipPill extends ConsumerWidget {
  final VoidCallback onTap;

  const _SkipPill({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Semantics(
      button: true,
      label: IntroCopy.skip,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.pillRadius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.space4,
                  vertical: AppSpacing.space2,
                ),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(
                    alpha: scheme.isDark ? 0.6 : 0.85,
                  ),
                  borderRadius: AppRadius.pillRadius,
                ),
                child: Text(
                  IntroCopy.skip,
                  style: AppTypography.typeLabel.copyWith(
                    color: scheme.textPrimary,
                    fontWeight: FontWeight.w600,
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

/// Three dots with a longer active dot.
class _PagerDots extends ConsumerWidget {
  final int index;
  final int count;

  const _PagerDots({required this.index, required this.count});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Semantics(
      label: 'Slide ${index + 1} of $count',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: AppMotion.standardOrNone(context),
              curve: AppMotion.standardCurve,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 26 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: i == index ? scheme.primary : scheme.border,
                borderRadius: AppRadius.pillRadius,
              ),
            ),
        ],
      ),
    );
  }
}

/// "Ages 1 to 5 · Private by default". Wraps onto two lines on narrow
/// phones or at large text sizes.
class _TrustLine extends ConsumerWidget {
  const _TrustLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final style = AppTypography.typeCaption.copyWith(
      color: scheme.textSecondary,
    );

    Widget item(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: scheme.textSecondary),
        const SizedBox(width: AppSpacing.space1),
        Flexible(child: Text(text, style: style)),
      ],
    );

    return Semantics(
      label: '${IntroCopy.trustAges}. ${IntroCopy.trustPrivate}.',
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.space2,
        runSpacing: AppSpacing.space1,
        children: [
          item(AppIcons.users, IntroCopy.trustAges),
          Text('·', style: style),
          item(AppIcons.shield, IntroCopy.trustPrivate),
        ],
      ),
    );
  }
}
