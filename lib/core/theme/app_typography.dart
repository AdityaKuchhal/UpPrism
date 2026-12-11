import 'package:flutter/material.dart';

/// The approved V2 type scale (Frontend Spec v3 §4) — Manrope carries every
/// title, heading, card title and big count; Inter does the reading. Both
/// are bundled locally (assets/fonts/, see pubspec.yaml), never fetched at
/// runtime.
///
/// These styles carry no [TextStyle.color] — callers apply a theme color
/// via `.copyWith(color: scheme.textPrimary)` (or similar), since color is
/// palette/brightness-dependent and these shapes are not. See
/// lib/core/theme/app_theme.dart for how the Material [TextTheme] is built
/// from these.
///
/// Content rules callers own (a TextStyle can't enforce them):
/// - Sentence case everywhere. The only uppercase is [overline], used only
///   for the questionnaire header ("DOMAIN 5 OF 8").
/// - Nothing smaller than [overline] (12 px).
/// - Counts, timers, dates and question numbers use [tabular].
///
/// All styles support system text scaling to >=200% without clipping when
/// used inside a container that can grow vertically (min-height, not fixed
/// height) — see lib/core/widgets/buttons/app_button.dart. Resolve the
/// active scale via `MediaQuery.textScalerOf(context)` ([TextScaler]).
class AppTypography {
  AppTypography._();

  static const manrope = 'Manrope';
  static const inter = 'Inter';

  // Tracking in the spec is in em; Flutter's letterSpacing is in logical
  // pixels, so each value below is em × font size.

  // ─── The 13 V2 styles ─────────────────────────────────────────────────

  /// type.display — Manrope 800, 30/36, -0.025em. Tab screen titles.
  static const typeDisplay = TextStyle(
    fontFamily: manrope,
    fontSize: 30,
    fontWeight: FontWeight.w800,
    height: 36 / 30,
    letterSpacing: -0.025 * 30,
  );

  /// type.title — Manrope 800, 29/36, -0.025em. Questions, flow headings,
  /// sheet titles.
  static const typeTitle = TextStyle(
    fontFamily: manrope,
    fontSize: 29,
    fontWeight: FontWeight.w800,
    height: 36 / 29,
    letterSpacing: -0.025 * 29,
  );

  /// type.feature — Manrope 800, 25/30, -0.02em. Today's pick.
  static const typeFeature = TextStyle(
    fontFamily: manrope,
    fontSize: 25,
    fontWeight: FontWeight.w800,
    height: 30 / 25,
    letterSpacing: -0.02 * 25,
  );

  /// type.section — Manrope 700, 19/24. Section headings.
  static const typeSection = TextStyle(
    fontFamily: manrope,
    fontSize: 19,
    fontWeight: FontWeight.w700,
    height: 24 / 19,
  );

  /// type.cardTitle — Manrope 800, 17.5/22, -0.01em. Activity cards,
  /// domain names in cards.
  static const typeCardTitle = TextStyle(
    fontFamily: manrope,
    fontSize: 17.5,
    fontWeight: FontWeight.w800,
    height: 22 / 17.5,
    letterSpacing: -0.01 * 17.5,
  );

  /// type.button — Inter 600, 17/22. Primary and outlined buttons.
  static const typeButton = TextStyle(
    fontFamily: inter,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 22 / 17,
  );

  /// type.answer — Inter 600, 17/22. Answer options, list item names.
  static const typeAnswer = TextStyle(
    fontFamily: inter,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 22 / 17,
  );

  /// type.bodyLarge — Inter 400, 16/24. Subtitles under page titles.
  static const typeBodyLarge = TextStyle(
    fontFamily: inter,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 24 / 16,
  );

  /// type.body — Inter 400, 15.5/23. Helper text, explanations, steps.
  static const typeBody = TextStyle(
    fontFamily: inter,
    fontSize: 15.5,
    fontWeight: FontWeight.w400,
    height: 23 / 15.5,
  );

  /// type.label — Inter 500, 14/20. Descriptions under labels, list values.
  static const typeLabel = TextStyle(
    fontFamily: inter,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 20 / 14,
  );

  /// type.caption — Inter 500, 13/18. Meta lines, counts, footnotes.
  static const typeCaption = TextStyle(
    fontFamily: inter,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 18 / 13,
  );

  /// type.micro — Inter 600, 12.5/16. Domain tags, stage labels, nav
  /// labels.
  static const typeMicro = TextStyle(
    fontFamily: inter,
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    height: 16 / 12.5,
  );

  /// type.bodyStrong — Inter 600, 15/22. Bar titles, emphasised body.
  static const typeBodyStrong = TextStyle(
    fontFamily: inter,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 22 / 15,
  );

  /// type.captionStrong — Inter 600, 13/18. Chips.
  static const typeCaptionStrong = TextStyle(
    fontFamily: inter,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 18 / 13,
  );

  /// type.microStrong — Inter 700, 12.5/16. Active tab label.
  static const typeMicroStrong = TextStyle(
    fontFamily: inter,
    fontSize: 12.5,
    fontWeight: FontWeight.w700,
    height: 16 / 12.5,
  );

  /// type.cardLabel — Manrope 700, 13.5/18, -0.01em. Focus card names.
  static const typeCardLabel = TextStyle(
    fontFamily: manrope,
    fontSize: 13.5,
    fontWeight: FontWeight.w700,
    height: 18 / 13.5,
    letterSpacing: -0.01 * 13.5,
  );

  /// type.numeral — Manrope 800, 18/24. Week strip dates.
  static const typeNumeral = TextStyle(
    fontFamily: manrope,
    fontSize: 18,
    fontWeight: FontWeight.w800,
    height: 24 / 18,
  );

  /// type.monogram — Manrope 800, 13/16. Child initial in the tab bar.
  static const typeMonogram = TextStyle(
    fontFamily: manrope,
    fontSize: 13,
    fontWeight: FontWeight.w800,
    height: 16 / 13,
  );

  /// type.overline — Inter 600, 12/16, 0.14em. Only the questionnaire
  /// header. Never a section label.
  static const typeOverline = TextStyle(
    fontFamily: inter,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 16 / 12,
    letterSpacing: 0.14 * 12,
  );

  /// Apply to counts, timers, dates and question numbers so digits don't
  /// jump as they change: `style.merge(AppTypography.tabular)`.
  static const tabular = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );

  // ─── Pre-V2 names ─────────────────────────────────────────────────────
  // Existing screens (FT-002 era) use these. Each now points at the
  // nearest V2 style so those screens pick up the V2 scale without
  // per-screen edits. New code should use the type* names above.

  /// → [typeDisplay].
  static const display = typeDisplay;

  /// → [typeTitle].
  static const h1 = typeTitle;

  /// → [typeFeature].
  static const h2 = typeFeature;

  /// → [typeSection].
  static const h3 = typeSection;

  /// → [typeAnswer] (Inter 600 — the old Inter "title" role).
  static const title = typeAnswer;

  /// → [typeBodyLarge].
  static const bodyLg = typeBodyLarge;

  /// → [typeBody].
  static const body = typeBody;

  /// → [typeLabel].
  static const label = typeLabel;

  /// → [typeButton].
  static const button = typeButton;

  /// → [typeCaption].
  static const caption = typeCaption;
}
