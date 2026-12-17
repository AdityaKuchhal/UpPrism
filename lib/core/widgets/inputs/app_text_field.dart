import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../theme/theme_provider.dart';
import '../../theme/app_icons.dart';
import '../feedback/shake.dart';

/// A text field (Frontend Spec v3 §6.2): minimum 56dp height (grows for
/// large text scale, never clips), radius 16, theme `surface` fill, 1px
/// `border-strong` outline, leading icon, type.body text. Focus is a 2px
/// `primary` ring; errors switch the outline to the `error` token.
///
/// - [label] renders persistently above the field (not placeholder-only)
///   — use [hint] for in-field placeholder text if you also want one.
/// - [helperText]/[errorText]: helper-text layout space is reserved
///   whenever either is non-null-capable for this field (pass
///   `reserveHelperSpace: true` when the field expects validation), so an
///   error appearing later doesn't jump the layout.
/// - [errorText] switches the border/text to the semantic `error` token.
///   The field never clears [controller]'s text on error — user input is
///   always preserved.
/// - Pass [focusNode] and call `.requestFocus()` on it externally to focus
///   this field first on submit if it's the first invalid one — this
///   widget doesn't know about sibling fields, so "focus the first
///   invalid field" is the caller's form-level responsibility to trigger.
/// - Password fields: set [obscureText] and provide [autofillHints]
///   (e.g. `[AutofillHints.password]`) — never disable paste/autofill.
class AppTextField extends ConsumerStatefulWidget {
  final String? label;
  final String? hint;
  final String? helperText;
  final String? errorText;
  final bool reserveHelperSpace;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool obscureText;
  final Iterable<String>? autofillHints;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final IconData? prefixIcon;
  final bool enabled;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  /// Change this on every submit (a counter) so the field shakes again
  /// when the same error comes back. The field also shakes whenever
  /// [errorText] itself changes.
  final Object? shakeTrigger;

  /// Room kept visible around the field when it scrolls into view above
  /// the keyboard. Make the bottom larger on a form's last field so the
  /// submit button below it comes into view too.
  final EdgeInsets scrollPadding;

  const AppTextField({
    super.key,
    this.label,
    this.hint,
    this.helperText,
    this.errorText,
    this.reserveHelperSpace = false,
    this.controller,
    this.focusNode,
    this.obscureText = false,
    this.autofillHints,
    this.keyboardType = TextInputType.text,
    this.validator,
    this.onChanged,
    this.prefixIcon,
    this.enabled = true,
    this.textInputAction,
    this.onSubmitted,
    this.shakeTrigger,
    this.scrollPadding = const EdgeInsets.all(20),
  });

  @override
  ConsumerState<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends ConsumerState<AppTextField> {
  late bool _obscured = widget.obscureText;
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  bool _focused = false;

  // The show/hide toggle is tap-only: left in the focus order, keyboard
  // "Next" from a password field would land on it instead of the next field.
  final FocusNode _toggleFocus = FocusNode(skipTraversal: true);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() => _focused = _focus.hasFocus));
  }

  @override
  void dispose() {
    if (widget.focusNode == null) _focus.dispose();
    _toggleFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final errorColor = AppColors.statusFor(
      AppColors.error,
      isDark: scheme.isDark,
    );

    final borderColor = hasError
        ? errorColor
        : (_focused ? scheme.primary : scheme.hairline);
    final borderWidth = _focused || hasError ? 2.0 : 1.0;
    final floating = widget.label == null && widget.hint != null;
    final outline = OutlineInputBorder(
      borderRadius: AppRadius.lgRadius,
      borderSide: BorderSide(color: borderColor, width: borderWidth),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: AppTypography.label.copyWith(color: scheme.textSecondary),
          ),
          const SizedBox(height: AppSpacing.space2),
        ],
        Shake(
          trigger: hasError ? (widget.errorText, widget.shakeTrigger) : null,
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focus,
            enabled: widget.enabled,
            obscureText: _obscured,
            keyboardType: widget.keyboardType,
            validator: widget.validator,
            onChanged: widget.onChanged,
            autofillHints: widget.autofillHints,
            textInputAction: widget.textInputAction,
            onFieldSubmitted: widget.onSubmitted,
            scrollPadding: widget.scrollPadding,
            style: AppTypography.typeBody.copyWith(
              color: widget.enabled ? scheme.textPrimary : scheme.disabledText,
            ),
            decoration: InputDecoration(
              // Without a label above, the hint is a floating label: it
              // rests in the field and lifts into a gap in the outline
              // once the field is focused or filled.
              labelText: floating ? widget.hint : null,
              hintText: floating ? null : widget.hint,
              hintStyle: AppTypography.typeBody.copyWith(
                color: scheme.textMuted,
              ),
              labelStyle: AppTypography.typeBody.copyWith(
                color: scheme.textMuted,
              ),
              floatingLabelStyle: AppTypography.typeBody.copyWith(
                color: hasError
                    ? errorColor
                    : (_focused ? scheme.primary : scheme.textSecondary),
                fontWeight: FontWeight.w600,
              ),
              constraints: const BoxConstraints(minHeight: 56),
              filled: true,
              fillColor: widget.enabled ? scheme.surface : scheme.disabledFill,
              prefixIcon: widget.prefixIcon != null
                  ? Icon(widget.prefixIcon, color: scheme.textMuted, size: 20)
                  : null,
              suffixIcon: widget.obscureText
                  ? IconButton(
                      focusNode: _toggleFocus,
                      onPressed: () => setState(() => _obscured = !_obscured),
                      // Cross-fade with a slight scale so the eye doesn't
                      // snap between states. Instant under reduced motion.
                      icon: AnimatedSwitcher(
                        duration: AppMotion.isReduced(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.8,
                              end: 1,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Icon(
                          _obscured ? AppIcons.eyeSlash : AppIcons.eye,
                          key: ValueKey(_obscured),
                          color: scheme.textMuted,
                          size: 20,
                        ),
                      ),
                      tooltip: _obscured ? 'Show password' : 'Hide password',
                    )
                  : (hasError
                        ? Icon(
                            AppIcons.warningCircle,
                            color: errorColor,
                            size: 20,
                          )
                        : null),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space4,
                vertical: AppSpacing.space4,
              ),
              border: outline,
              enabledBorder: outline,
              focusedBorder: outline,
              errorBorder: outline,
              focusedErrorBorder: outline,
              disabledBorder: outline,
              // Errors are rendered by this widget's own helper/error row
              // below, not Flutter's default error text, so spacing stays
              // consistent with [reserveHelperSpace].
              errorStyle: const TextStyle(height: 0, fontSize: 0),
            ),
          ),
        ),
        if (hasError ||
            widget.helperText != null ||
            widget.reserveHelperSpace) ...[
          const SizedBox(height: AppSpacing.space1),
          // Min height (not fixed) so a long message or 200% text wraps
          // instead of clipping.
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 18),
            child: hasError
                ? Text(
                    widget.errorText!,
                    style: AppTypography.caption.copyWith(color: errorColor),
                  )
                : (widget.helperText != null
                      ? Text(
                          widget.helperText!,
                          style: AppTypography.caption.copyWith(
                            color: scheme.textMuted,
                          ),
                        )
                      : null),
          ),
        ],
      ],
    );
  }
}
