import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/onboarding/presentation/providers/onboarding_provider.dart';
import 'app_colors.dart';

// ─── Preference keys ──────────────────────────────────────────────────────────

/// childId -> ThemeFamily name. Older builds stored 'boy'/'girl' here; those
/// are read as Ocean/Blossom (see [_familyFromStored]).
const _kFamilyOverrides = 'theme_palette_overrides_by_child';
const _kThemeMode = 'theme_mode';

// ─── Theme mode (brightness axis — separate from the theme family) ────────────

enum AppThemeMode { light, dark, system }

ThemeFamily? _familyFromStored(String raw) => switch (raw) {
      'sprout' => ThemeFamily.sprout,
      'ocean' || 'boy' => ThemeFamily.ocean,
      'blossom' || 'girl' => ThemeFamily.blossom,
      _ => null,
    };

// ─── State ────────────────────────────────────────────────────────────────────

class ThemeState {
  /// childId -> optional look chosen in Profile > Appearance, remembered per
  /// child on this device. A child with no entry uses Sprout, the default
  /// for everyone (Frontend Spec v3 §3.6). A family is never chosen from a
  /// child's gender.
  final Map<String, ThemeFamily> familyOverrides;

  final AppThemeMode themeMode;

  /// Last-known platform brightness, kept live via
  /// [WidgetsBindingObserver.didChangePlatformBrightness] so
  /// [AppThemeMode.system] switches immediately on OS change without
  /// needing a BuildContext.
  final Brightness systemBrightness;

  const ThemeState({
    this.familyOverrides = const {},
    this.themeMode = AppThemeMode.system,
    this.systemBrightness = Brightness.light,
  });

  /// Resolved light/dark, folding [AppThemeMode.system] against
  /// [systemBrightness].
  bool get resolvedIsDark => switch (themeMode) {
        AppThemeMode.light => false,
        AppThemeMode.dark => true,
        AppThemeMode.system => systemBrightness == Brightness.dark,
      };

  ThemeState copyWith({
    Map<String, ThemeFamily>? familyOverrides,
    AppThemeMode? themeMode,
    Brightness? systemBrightness,
  }) =>
      ThemeState(
        familyOverrides: familyOverrides ?? this.familyOverrides,
        themeMode: themeMode ?? this.themeMode,
        systemBrightness: systemBrightness ?? this.systemBrightness,
      );
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class ThemeNotifier extends StateNotifier<ThemeState> with WidgetsBindingObserver {
  /// With [prefs] (main() reads them before runApp) the saved mode and
  /// looks apply on the first frame. Without, they load asynchronously.
  ThemeNotifier({SharedPreferences? prefs})
      : super(ThemeState(
          // Routed through WidgetsBinding, not the bare dart:ui
          // PlatformDispatcher.instance singleton — the latter isn't the
          // object Flutter's test framework overrides
          // (tester.platformDispatcher.platformBrightnessTestValue), so
          // using it directly would silently ignore both tests and any
          // future runtime override mechanism.
          systemBrightness: WidgetsBinding.instance.platformDispatcher.platformBrightness,
        )) {
    WidgetsBinding.instance.addObserver(this);
    if (prefs != null) {
      _apply(prefs);
    } else {
      _load();
    }
  }

  @override
  void didChangePlatformBrightness() {
    state = state.copyWith(
      systemBrightness: WidgetsBinding.instance.platformDispatcher.platformBrightness,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    // The provider can be disposed while prefs load (tests, hot restart).
    if (!mounted) return;
    _apply(prefs);
  }

  void _apply(SharedPreferences prefs) {
    final overrides = <String, ThemeFamily>{};
    final rawOverrides = prefs.getString(_kFamilyOverrides);
    if (rawOverrides != null) {
      try {
        final decoded = jsonDecode(rawOverrides) as Map<String, dynamic>;
        decoded.forEach((childId, value) {
          final family = value is String ? _familyFromStored(value) : null;
          if (family != null) overrides[childId] = family;
        });
      } catch (_) {
        // Corrupt/old-format prefs value — fall back to no overrides
        // rather than crash startup.
      }
    }

    final rawMode = prefs.getString(_kThemeMode);
    final matches = AppThemeMode.values.where((m) => m.name == rawMode);
    final themeMode = matches.isEmpty ? AppThemeMode.system : matches.first;

    state = state.copyWith(familyOverrides: overrides, themeMode: themeMode);
  }

  /// Sets (or, with `family: null`, clears) the optional look for one
  /// child, persisted per that child's id. Semantic and domain colours are
  /// family-independent by construction (see [AppColors]).
  Future<void> setFamilyOverride(String childId, ThemeFamily? family) async {
    final next = Map<String, ThemeFamily>.from(state.familyOverrides);
    if (family == null || family == ThemeFamily.sprout) {
      next.remove(childId);
    } else {
      next[childId] = family;
    }
    state = state.copyWith(familyOverrides: next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kFamilyOverrides,
      jsonEncode(next.map((k, v) => MapEntry(k, v.name))),
    );
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeMode, mode.name);
  }
}

// ─── Providers ────────────────────────────────────────────────────────────────

/// Holds the current [ThemeState]. keepAlive so it survives route changes.
final themeNotifierProvider =
    StateNotifierProvider<ThemeNotifier, ThemeState>(
  (ref) => ThemeNotifier(prefs: ref.watch(startupPreferencesProvider)),
);

/// SharedPreferences read in main() before runApp, so the saved appearance
/// is on the first frame instead of switching after it. Null in tests and
/// anywhere it isn't overridden.
final startupPreferencesProvider = Provider<SharedPreferences?>((_) => null);

/// Derives the active [AppColorScheme]. Widgets read this to get colors;
/// they don't touch [ThemeState] directly.
///
/// Resolution: Sprout, unless the active child (`childNotifierProvider`)
/// has an optional look chosen for them. Before any child exists
/// (splash/auth/onboarding) it is always Sprout. Brightness comes from
/// [AppThemeMode], resolving [AppThemeMode.system] against the live
/// platform brightness.
final activeColorSchemeProvider = Provider<AppColorScheme>((ref) {
  final themeState = ref.watch(themeNotifierProvider);
  final activeChild = ref.watch(childNotifierProvider);

  final family = activeChild == null
      ? ThemeFamily.sprout
      : themeState.familyOverrides[activeChild.id] ?? ThemeFamily.sprout;

  return AppColors.of(family, isDark: themeState.resolvedIsDark);
});
