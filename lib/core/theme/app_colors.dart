import 'package:flutter/material.dart';

/// The three theme families from Frontend Spec v3 §3.1. Sprout is the brand
/// family and the default for everyone; Ocean and Blossom are optional looks
/// chosen in Profile > Appearance. A family is never derived from a child's
/// gender.
enum ThemeFamily { sprout, ocean, blossom }

/// A single resolved color scheme for one theme family + brightness pair.
///
/// Field names are the Frontend Spec v3 §3.2 tokens in Dart case
/// (`primary-strong` -> [primaryStrong], `surface-soft` -> [surfaceSoft]...).
/// See [AppColors] for where each hex comes from.
class AppColorScheme {
  final Color primary;

  /// Pressed/hover state of primary buttons and the lower stop of the raised
  /// finish. Darker in light themes, lighter in dark themes.
  final Color primaryStrong;

  /// Text and icons on a filled primary surface. White in light themes; the
  /// theme background in dark themes, where white fails contrast.
  final Color onPrimary;

  /// Selected answer rows (quiet state), selected filter chips and soft
  /// brand highlights.
  final Color primaryTint;

  final Color secondary;

  /// Soft highlights and illustration fills. Decorative only.
  final Color accent;

  final Color background;

  /// Cards, sheets, fields and inputs.
  final Color surface;

  /// Soft top panels, section groups and grouped content.
  final Color surfaceSoft;

  /// Modals, sheets and elevated cards.
  final Color surfaceRaised;

  /// Decorative card borders and dividers (~1.3:1) — never the only cue for
  /// a control.
  final Color border;

  /// Input outlines, unselected answer rows and checkbox frames. Meets 3:1
  /// against [surface].
  final Color borderStrong;

  final Color textPrimary;
  final Color textSecondary;

  /// Disabled-state fill/text — fixed per brightness, not per family.
  final Color disabledFill;
  final Color disabledText;

  final ThemeFamily family;
  final bool isDark;

  const AppColorScheme({
    required this.primary,
    required this.primaryStrong,
    required this.onPrimary,
    required this.primaryTint,
    required this.secondary,
    required this.accent,
    required this.background,
    required this.surface,
    required this.surfaceSoft,
    required this.surfaceRaised,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.disabledFill,
    required this.disabledText,
    required this.family,
    required this.isDark,
  });

  // ─── Compatibility aliases ────────────────────────────────────────────
  // Pre-V2 call sites read these names. They resolve to V2 tokens so those
  // screens pick up the new look without per-screen edits. New code should
  // use the spec-named fields above.

  /// The pre-V2 secondary background tier: [surfaceSoft] in light themes,
  /// [surfaceRaised] in dark themes.
  Color get surfaceElevated => isDark ? surfaceRaised : surfaceSoft;

  /// = [accent].
  Color get primaryLight => accent;

  /// [textSecondary] at reduced opacity — a third, quieter text tier.
  Color get textMuted => textSecondary.withValues(alpha: 0.7);

  /// Semi-opaque [surface] for glass effects — see GlassCard
  /// (lib/core/widgets/cards/glass_card.dart) for the opacity reasoning.
  Color get glassBase => surface.withValues(alpha: isDark ? 0.82 : 0.88);

  /// Semi-opaque [border] to match [glassBase].
  Color get glassBorder => border.withValues(alpha: 0.6);

  /// Text/icon color on a [secondary]-colored surface. Same rule as
  /// [onPrimary].
  Color get onSecondary => onPrimary;

  // ─── Extended tokens (spec 4.4, 4.12, 4.13) ──────────────────────────
  // Sprout returns the drawn values exactly. Ocean and Blossom have no
  // drawn screens (N-07), so theirs are derived from their own core
  // tokens the same way, keeping each theme's hue.

  bool get _sprout => family == ThemeFamily.sprout;

  Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  /// Raised finish, top and bottom stops. Light: primary to
  /// primary-strong, darkened where white labels need it (Sprout #298375
  /// 4.57:1, Blossom #A05A7F 4.93:1). Dark: primary-strong to primary.
  Color get raisedTop {
    if (isDark) return primaryStrong;
    return switch (family) {
      ThemeFamily.sprout => const Color(0xFF298375),
      ThemeFamily.ocean => primary,
      ThemeFamily.blossom => const Color(0xFFA05A7F),
    };
  }

  Color get raisedBottom {
    if (isDark) return primary;
    return switch (family) {
      ThemeFamily.sprout => const Color(0xFF1F6C61),
      ThemeFamily.ocean => const Color(0xFF2B6194),
      ThemeFamily.blossom => const Color(0xFF8E4D70),
    };
  }

  /// The soft top panel's two stops (surface-soft to a slightly deeper
  /// tone).
  List<Color> get panelColors => _sprout
      ? (isDark
            ? const [Color(0xFF162829), Color(0xFF1B3031)]
            : const [Color(0xFFE5F4F0), Color(0xFFD9EFE8)])
      : [
          surfaceSoft,
          isDark
              ? _mix(surfaceSoft, surfaceRaised, 0.6)
              : _mix(surfaceSoft, accent, 0.12),
        ];

  /// Card outlines. Light: #E1EEEA in Sprout.
  Color get cardBorder => isDark
      ? border
      : _sprout
      ? const Color(0xFFE1EEEA)
      : _mix(border, surface, 0.4);

  /// Translucent edge for cards and rows: ink at low alpha, so it reads
  /// the same on any surface instead of a solid tinted outline.
  Color get hairline => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : textPrimary.withValues(alpha: 0.07);

  /// Resting outline of a checkbox: ink at alpha, still 3:1 against
  /// the surface so the control reads as one.
  Color get controlEdge => isDark
      ? Colors.white.withValues(alpha: 0.5)
      : textPrimary.withValues(alpha: 0.45);

  /// Row hairlines inside cards. Light: #E8F0EE in Sprout.
  Color get divider => isDark
      ? border
      : _sprout
      ? const Color(0xFFE8F0EE)
      : _mix(border, surface, 0.55);

  /// Outlined buttons and segmented tracks. Light: #D1E4DE in Sprout.
  Color get fieldBorder => isDark
      ? border
      : _sprout
      ? const Color(0xFFD1E4DE)
      : _mix(border, primary, 0.04);

  /// Running text, between text-primary and text-secondary.
  Color get textBody => _sprout
      ? (isDark ? const Color(0xFFC9D6D4) : const Color(0xFF3E5656))
      : _mix(textPrimary, textSecondary, isDark ? 0.45 : 0.6);

  /// Soft glow behind illustrations. Sprout's light accent in both modes,
  /// as drawn.
  Color get glow => _sprout ? const Color(0xFF99CABC) : accent;

  /// Monogram circle on an unselected tab. Light: #D3ECE4 in Sprout.
  Color get monogramFill => isDark
      ? primaryTint
      : _sprout
      ? const Color(0xFFD3ECE4)
      : _mix(primaryTint, accent, 0.3);
}

/// Static color tokens: the six theme token sets, semantic colors,
/// developmental-domain accents, and fixed accessibility constants.
///
/// Resolve the active scheme through `activeColorSchemeProvider`
/// (lib/core/theme/theme_provider.dart), or directly with [AppColors.of].
class AppColors {
  AppColors._();

  // All six sets are Frontend Spec v3 §3.2, verbatim.

  // ─── Sprout Light (brand + default) ────────────────────────────────────
  static const sproutLight = AppColorScheme(
    primary:       Color(0xFF25786C),
    primaryStrong: Color(0xFF145C53),
    onPrimary:     Color(0xFFFFFFFF),
    primaryTint:   Color(0xFFE5EFED),
    secondary:     Color(0xFF648B6C),
    accent:        Color(0xFF99CABC),
    background:    Color(0xFFF6FBFA),
    surface:       Color(0xFFFFFFFF),
    surfaceSoft:   Color(0xFFE5F4F0),
    surfaceRaised: Color(0xFFFFFFFF),
    border:        Color(0xFFD6E5E2),
    borderStrong:  Color(0xFF879895),
    textPrimary:   Color(0xFF112E30),
    textSecondary: Color(0xFF536868),
    disabledFill:  _disabledFillLight,
    disabledText:  _disabledTextLight,
    family:        ThemeFamily.sprout,
    isDark:        false,
  );

  // ─── Sprout Dark ───────────────────────────────────────────────────────
  static const sproutDark = AppColorScheme(
    primary:       Color(0xFF74C2B5),
    primaryStrong: Color(0xFF8ED8CB),
    onPrimary:     Color(0xFF0B1718),
    primaryTint:   Color(0xFF243F3D),
    secondary:     Color(0xFF8EB795),
    accent:        Color(0xFFA9D6C9),
    background:    Color(0xFF0B1718),
    surface:       Color(0xFF122223),
    surfaceSoft:   Color(0xFF162829),
    surfaceRaised: Color(0xFF1B2E2F),
    border:        Color(0xFF2C4041),
    borderStrong:  Color(0xFF586E6F),
    textPrimary:   Color(0xFFF1F6F5),
    textSecondary: Color(0xFFAABCBA),
    disabledFill:  _disabledFillDark,
    disabledText:  _disabledTextDark,
    family:        ThemeFamily.sprout,
    isDark:        true,
  );

  // ─── Ocean Light (optional look) ───────────────────────────────────────
  static const oceanLight = AppColorScheme(
    primary:       Color(0xFF356FA8),
    primaryStrong: Color(0xFF255780),
    onPrimary:     Color(0xFFFFFFFF),
    primaryTint:   Color(0xFFE7EEF5),
    // FT-069: secondary and text-secondary darkened from the spec's
    // #66A6B8 / #607585, which the spec's own contrast table flags (icons
    // 2.72:1, text on surface-soft 4.26:1).
    secondary:     Color(0xFF579DB1),
    accent:        Color(0xFF8FC7D8),
    background:    Color(0xFFF6FAFD),
    surface:       Color(0xFFFFFFFF),
    surfaceSoft:   Color(0xFFEAF3F8),
    surfaceRaised: Color(0xFFFFFFFF),
    border:        Color(0xFFD8E6EE),
    borderStrong:  Color(0xFF89979F),
    textPrimary:   Color(0xFF183247),
    textSecondary: Color(0xFF5C7080),
    disabledFill:  _disabledFillLight,
    disabledText:  _disabledTextLight,
    family:        ThemeFamily.ocean,
    isDark:        false,
  );

  // ─── Ocean Dark ────────────────────────────────────────────────────────
  static const oceanDark = AppColorScheme(
    primary:       Color(0xFF73A9DB),
    primaryStrong: Color(0xFF8BBFF0),
    onPrimary:     Color(0xFF0D1822),
    primaryTint:   Color(0xFF263D50),
    secondary:     Color(0xFF65B1BE),
    accent:        Color(0xFF9ACCDD),
    background:    Color(0xFF0D1822),
    surface:       Color(0xFF152532),
    surfaceSoft:   Color(0xFF182B39),
    surfaceRaised: Color(0xFF1C3040),
    border:        Color(0xFF29404F),
    borderStrong:  Color(0xFF587081),
    textPrimary:   Color(0xFFF2F7FA),
    textSecondary: Color(0xFFA7BBC8),
    disabledFill:  _disabledFillDark,
    disabledText:  _disabledTextDark,
    family:        ThemeFamily.ocean,
    isDark:        true,
  );

  // ─── Blossom Light (optional look) ─────────────────────────────────────
  static const blossomLight = AppColorScheme(
    // FT-069: darkened from the spec's #A95F86, which the spec's contrast
    // table flags (white labels 4.49:1, text on background 4.27:1).
    primary:       Color(0xFFA65981),
    primaryStrong: Color(0xFF85476A),
    onPrimary:     Color(0xFFFFFFFF),
    primaryTint:   Color(0xFFF5ECF0),
    secondary:     Color(0xFF9875B5),
    accent:        Color(0xFFD7A3BC),
    background:    Color(0xFFFCF8FB),
    surface:       Color(0xFFFFFFFF),
    surfaceSoft:   Color(0xFFF7EAF1),
    surfaceRaised: Color(0xFFFFFFFF),
    border:        Color(0xFFECD9E3),
    borderStrong:  Color(0xFFA29099),
    textPrimary:   Color(0xFF442C3B),
    textSecondary: Color(0xFF796471),
    disabledFill:  _disabledFillLight,
    disabledText:  _disabledTextLight,
    family:        ThemeFamily.blossom,
    isDark:        false,
  );

  // ─── Blossom Dark ──────────────────────────────────────────────────────
  static const blossomDark = AppColorScheme(
    primary:       Color(0xFFD58FB2),
    primaryStrong: Color(0xFFEAA6C8),
    onPrimary:     Color(0xFF1B1218),
    primaryTint:   Color(0xFF48313E),
    secondary:     Color(0xFFB49AD0),
    accent:        Color(0xFFE1B3CB),
    background:    Color(0xFF1B1218),
    surface:       Color(0xFF291C25),
    surfaceSoft:   Color(0xFF2F202A),
    surfaceRaised: Color(0xFF35242F),
    border:        Color(0xFF493340),
    borderStrong:  Color(0xFF7B6371),
    textPrimary:   Color(0xFFFAF3F7),
    textSecondary: Color(0xFFCBB5C1),
    disabledFill:  _disabledFillDark,
    disabledText:  _disabledTextDark,
    family:        ThemeFamily.blossom,
    isDark:        true,
  );

  // ─── Disabled state ─────────────────────────────────────────────────────
  // Fixed per brightness, not per palette family (spec, §3 + component
  // spec). Light values are spec-given. Dark values are derived — the spec
  // doesn't give them explicitly, and its light-mode pair (#E2E8F0 fill /
  // #94A3B8 text) would be low-contrast against Ocean Dark/Blossom Dark
  // backgrounds. Chosen: a muted neutral close to the dark surface-raised
  // tone for fill, and a dimmed neutral (not palette text-secondary, to
  // stay palette-independent) for text — both checked to keep >=3:1
  // contrast against the two dark backgrounds while clearly reading as
  // "inactive" rather than "primary" text.
  static const _disabledFillLight = Color(0xFFE2E8F0);
  static const _disabledTextLight = Color(0xFF94A3B8);
  static const _disabledFillDark  = Color(0xFF2A3844);
  static const _disabledTextDark  = Color(0xFF64748B);

  // ─── Fixed third-party brand colors (documented exceptions) ────────────
  // Genuinely fixed — not part of the adaptive palette system, and
  // shouldn't be: this is Google's own brand mark, not an UpPrism token.
  // Centralized here instead of inline in auth_page.dart per FT-002.

  /// Google "G" logo blue, used only on the "Continue with Google" button.
  static const googleBrandBlue = Color(0xFF4285F4);

  // ─── Resolver ──────────────────────────────────────────────────────────

  /// The [AppColorScheme] for a theme family + brightness pair.
  static AppColorScheme of(ThemeFamily family, {required bool isDark}) =>
      switch (family) {
        ThemeFamily.sprout => isDark ? sproutDark : sproutLight,
        ThemeFamily.ocean => isDark ? oceanDark : oceanLight,
        ThemeFamily.blossom => isDark ? blossomDark : blossomLight,
      };

  // ─── Semantic colors (single set, not family-specific) ────────────────
  // Frontend Spec v3 §3.4. The light values are also used for filled
  // buttons with white text in every theme; dark themes use the lighter
  // value for status text and icons (see [statusFor]).

  static const success = Color(0xFF15803D);
  static const warning = Color(0xFFB45309);
  static const error   = Color(0xFFB91C1C);
  static const info    = Color(0xFF0369A1);

  static const successDark = Color(0xFF4ADE80);
  static const warningDark = Color(0xFFFBBF24);
  static const errorDark   = Color(0xFFF87171);
  static const infoDark    = Color(0xFF38BDF8);

  /// Status text/icon colour for the current brightness: the light value
  /// in light themes, the lighter value in dark themes.
  static Color statusFor(Color lightStatus, {required bool isDark}) {
    if (!isDark) return lightStatus;
    if (lightStatus == success) return successDark;
    if (lightStatus == warning) return warningDark;
    if (lightStatus == error) return errorDark;
    if (lightStatus == info) return infoDark;
    return lightStatus;
  }

  // ─── Fixed accessibility constants (same across all palettes) ──────────
  // Deliberately palette-independent per the Frontend Spec — kept
  // consistent across all six themes as an accessibility convention.

  /// Text input focus ring.
  static const focusRing = Color(0xFF2563EB);

  /// Modal/bottom-sheet scrim, ~45% black.
  static const scrim = Color.fromRGBO(0, 0, 0, 0.45);

  // ─── Developmental domain accents (single set, not family-specific) ───
  // Frontend Spec v3 §3.5: the muted V2 set. Secondary encoding only — a
  // 3px bar, a 10-12% tinted icon tile or a small tag colour; never the
  // sole indicator of a domain and never a full card fill. The constants
  // below are the light-theme values; dark themes use [domainColorsDark].

  static const domainFineMotor          = Color(0xFFA15B7B); // Berry
  static const domainGrossMotor         = Color(0xFFA16336); // Clay
  static const domainDailyLiving        = Color(0xFF538349); // Sage
  static const domainSensory            = Color(0xFF268099); // Lagoon
  static const domainAttentionPlay      = Color(0xFF8D619A); // Plum
  static const domainCognitive          = Color(0xFF4079AC); // Slate blue
  static const domainSocialEmotional    = Color(0xFF926E24); // Ochre
  static const domainCommunication      = Color(0xFF6F6BAD); // Periwinkle

  /// = [domainDailyLiving]. Pre-FT-002 name for the same domain — kept so
  /// existing call sites (priority_cards.dart, activity_card.dart) keep
  /// compiling; new code should use [domainDailyLiving] or [domainColors].
  static const domainAdaptive = domainDailyLiving;

  /// Domain name -> light-theme accent, keyed exactly as the Frontend Spec
  /// names them, in questionnaire order.
  static const Map<String, Color> domainColors = {
    'Fine Motor':         domainFineMotor,
    'Gross Motor':        domainGrossMotor,
    'Daily Living':       domainDailyLiving,
    'Sensory':            domainSensory,
    'Attention & Play':   domainAttentionPlay,
    'Cognitive':          domainCognitive,
    'Social & Emotional': domainSocialEmotional,
    'Communication':      domainCommunication,
  };

  /// Domain name -> dark-theme accent.
  static const Map<String, Color> domainColorsDark = {
    'Fine Motor':         Color(0xFFE19DBA),
    'Gross Motor':        Color(0xFFE1A57C),
    'Daily Living':       Color(0xFF96C38C),
    'Sensory':            Color(0xFF72C1DA),
    'Attention & Play':   Color(0xFFCDA2DA),
    'Cognitive':          Color(0xFF86BAEB),
    'Social & Emotional': Color(0xFFD1AF70),
    'Communication':      Color(0xFFAEADEC),
  };

  /// The accent for [domain] in the current brightness, or null if the
  /// name isn't one of the eight domains.
  static Color? domainColorFor(String domain, {required bool isDark}) =>
      (isDark ? domainColorsDark : domainColors)[domain];

  // ─── Legacy static aliases (used by existing screens pre-FT-002) ──────
  // Non-adaptive (they don't follow theme family or dark mode) — new code
  // should use AppColorScheme fields via activeColorSchemeProvider instead.
  // They mirror Sprout Light, the V2 default, so the screens still using
  // them pick up the V2 look without per-screen edits. Literals rather
  // than `sproutLight.field` because Dart const expressions can't read
  // instance fields.
  static const primary      = Color(0xFF25786C); // = sproutLight.primary
  static const primaryLight = Color(0xFF99CABC); // = sproutLight.accent

  static const textPrimary   = Color(0xFF112E30); // = sproutLight.textPrimary
  static const textSecondary = Color(0xFF536868); // = sproutLight.textSecondary
  static const textMuted     = Color(0xFF879895); // = sproutLight.borderStrong

  static const grey50  = Color(0xFFFAFAFA);
  static const grey100 = Color(0xFFF5F5F5);
  static const grey200 = Color(0xFFEEEEEE);
  static const grey300 = Color(0xFFE0E0E0);
  static const grey400 = Color(0xFFBDBDBD);
  static const grey500 = Color(0xFF9E9E9E);
  static const grey600 = Color(0xFF757575);
  static const grey700 = Color(0xFF616161);
  static const grey800 = Color(0xFF424242);
  static const grey900 = Color(0xFF212121);

  static const white = Color(0xFFFFFFFF);
  static const black = Color(0xFF000000);

  static const secondary      = Color(0xFF648B6C); // = sproutLight.secondary
  static const secondaryLight = Color(0xFFC1D1C4); // secondary at ~40% over white

  static const accent      = Color(0xFF99CABC); // = sproutLight.accent
  static const accentLight = Color(0xFFCCE5DE); // accent at ~50% over white

  static const successLight = Color(0xFF86D4A3);
  static const infoLight    = Color(0xFF7EB8DC);

  static const backgroundPrimary   = Color(0xFFF6FBFA); // = sproutLight.background
  static const backgroundSecondary = Color(0xFFE5F4F0); // = sproutLight.surfaceSoft

  static const border = Color(0xFFD6E5E2); // = sproutLight.border
  static const shadow = Color(0x0D0F172A);
}
