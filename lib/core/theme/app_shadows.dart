import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Elevation tokens per the Frontend Spec.
///
/// The spec's shadow values (§ shadow-1/shadow-2) read as light-mode-tuned
/// — a dark, low-opacity shadow barely registers on a dark background. The
/// spec doesn't give explicit dark-mode values, so dark elevation here uses
/// a different mechanism entirely: a subtle light-tinted border/overlay
/// instead of a shadow (shadows can't be lighter than the page behind
/// them, which is what "elevated" would need on a dark background — a
/// highlight border is the standard substitute in dark UI design). See
/// [elevation1]/[elevation2]/[darkElevationBorder].
class AppShadows {
  AppShadows._();

  /// Subtle floating controls/cards. Light mode only — see [elevation1].
  static const List<BoxShadow> shadow1 = [
    BoxShadow(
      color: Color.fromRGBO(15, 23, 42, 0.05),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  /// Modals/elevated hero cards. Light mode only — see [elevation2].
  static const List<BoxShadow> shadow2 = [
    BoxShadow(
      color: Color.fromRGBO(15, 23, 42, 0.08),
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
  ];

  /// Glass blur sigma range from the spec (12-16px); use [glassBlur] as the
  /// default unless a specific surface calls for the min/max.
  static const double glassBlurMin = 12;
  static const double glassBlurMax = 16;
  static const double glassBlur = 14;

  /// Dark-mode elevation substitute: a light-tinted 1px border instead of a
  /// shadow. [opacity] defaults to a level tuned for [shadow1]-equivalent
  /// (subtle); pass a higher value (e.g. 0.14) for [shadow2]-equivalent
  /// (more prominent, modals/hero cards).
  static Border darkElevationBorder({double opacity = 0.08}) =>
      Border.all(color: Colors.white.withValues(alpha: opacity), width: 1);

  /// Shadow list for a "resting" elevated surface (cards, floating
  /// controls). Empty in dark mode — pair with [darkElevationBorder] there.
  static List<BoxShadow> elevation1(bool isDark) => isDark ? const [] : shadow1;

  /// Shadow list for a "raised" elevated surface (modals, hero cards).
  /// Empty in dark mode — pair with `darkElevationBorder(opacity: 0.14)`.
  static List<BoxShadow> elevation2(bool isDark) => isDark ? const [] : shadow2;

  // ─── Raised teal finish (Frontend Spec v3 §3.2) ───────────────────────
  // Selected and completed states share one finish: a gradient from
  // primary to primary-strong, a soft top highlight and a lower inner
  // shadow, with on-primary content. Rendered by RaisedSurface
  // (lib/core/widgets/cards/raised_surface.dart) — never rebuilt per screen.

  /// Base fill: primary at the top to primary-strong at the bottom.
  /// Built top stop: one step darker than the drawn #2A8577 so white
  /// labels pass AA (4.57:1).

  /// Light: #298375 → #1F6C61. Dark themes run light at the top: Sprout
  /// Dark is #8ED8CB → #74C2B5 (primary-strong → primary).
  static LinearGradient raisedGradient(AppColorScheme scheme) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [scheme.raisedTop, scheme.raisedBottom],
  );

  // Raised outer shadows by size, light themes only.
  // Tinted with the theme's raised-bottom colour.
  static List<BoxShadow> raisedSm(AppColorScheme s) => [
    BoxShadow(
      color: s.raisedBottom.withValues(alpha: 0.22),
      blurRadius: 14,
      offset: const Offset(0, 6),
    ),
  ];
  static List<BoxShadow> raisedMd(AppColorScheme s) => [
    BoxShadow(
      color: s.raisedBottom.withValues(alpha: 0.24),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ];
  static List<BoxShadow> raisedLg(AppColorScheme s) => [
    BoxShadow(
      color: s.raisedBottom.withValues(alpha: 0.30),
      blurRadius: 30,
      offset: const Offset(0, 16),
    ),
    BoxShadow(
      color: s.raisedBottom.withValues(alpha: 0.18),
      blurRadius: 8,
      offset: const Offset(0, 3),
    ),
  ];

  // Teal-ink elevation, light themes only (#112E30).
  static const elev1 = [
    BoxShadow(color: Color(0x0D112E30), blurRadius: 14, offset: Offset(0, 4)),
  ];
  static const elev2 = [
    BoxShadow(color: Color(0x14112E30), blurRadius: 18, offset: Offset(0, 8)),
  ];
  static const elev3 = [
    BoxShadow(color: Color(0x0F112E30), blurRadius: 30, offset: Offset(0, 12)),
  ];
  static const elevFloat = [
    BoxShadow(color: Color(0x1F112E30), blurRadius: 30, offset: Offset(0, 10)),
  ];

  /// Painted over the fill: a soft top highlight fading out, then a lower
  /// inner shadow. Dark themes get a gentler highlight, since their
  /// gradient already runs light.
  static LinearGradient raisedSheen(AppColorScheme scheme) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: const [0, 0.45, 0.75, 1],
    colors: [
      Colors.white.withValues(alpha: scheme.isDark ? 0.10 : 0.18),
      Colors.white.withValues(alpha: 0),
      Colors.black.withValues(alpha: 0),
      Colors.black.withValues(alpha: scheme.isDark ? 0.06 : 0.10),
    ],
  );

  /// The soft primary-tinted glow under a raised control in light themes.
  /// None in dark themes (see the class comment on dark elevation).
  static List<BoxShadow> raisedGlow(AppColorScheme scheme) => scheme.isDark
      ? const []
      : [
          BoxShadow(
            color: scheme.primaryStrong.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ];
}
