import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_typography.dart';
import '../../theme/theme_provider.dart';

/// Six-box verification code entry (Frontend Spec v3 §6.2).
///
/// One real text field sits underneath the boxes, so paste (all six digits
/// at once), the iOS/Android one-time-code autofill, backspace and screen
/// readers all behave like a normal field; the boxes only draw it. The box
/// that will take the next digit gets the primary ring.
class CodeInput extends ConsumerStatefulWidget {
  static const length = 6;

  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool hasError;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  /// Called once all six digits are in.
  final ValueChanged<String>? onCompleted;

  const CodeInput({
    super.key,
    required this.controller,
    this.focusNode,
    this.hasError = false,
    this.enabled = true,
    this.autofocus = true,
    this.onChanged,
    this.onCompleted,
  });

  @override
  ConsumerState<CodeInput> createState() => _CodeInputState();
}

class _CodeInputState extends ConsumerState<CodeInput> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_rebuild);
    widget.controller.addListener(_rebuild);
  }

  @override
  void dispose() {
    _focus.removeListener(_rebuild);
    widget.controller.removeListener(_rebuild);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _onChanged(String value) {
    widget.onChanged?.call(value);
    if (value.length == CodeInput.length) widget.onCompleted?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final code = widget.controller.text;
    final focused = _focus.hasFocus && widget.enabled;
    final activeIndex = code.length.clamp(0, CodeInput.length - 1);
    final errorColor = AppColors.statusFor(
      AppColors.error,
      isDark: scheme.isDark,
    );

    Widget box(int i) {
      final digit = i < code.length ? code[i] : '';
      final isActive =
          focused && i == activeIndex && code.length < CodeInput.length;
      final borderColor = widget.hasError
          ? errorColor
          : (isActive ? scheme.primary : scheme.borderStrong);

      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            constraints: const BoxConstraints(minHeight: 60),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.enabled ? scheme.surface : scheme.disabledFill,
              borderRadius: AppRadius.lgRadius,
              border: Border.all(
                color: borderColor,
                width: isActive || widget.hasError ? 2 : 1,
              ),
              // Soft halo around the active box, as in the V2 deck.
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.18),
                        spreadRadius: 4,
                      ),
                    ]
                  : null,
            ),
            child: digit.isNotEmpty
                ? Text(
                    digit,
                    style: AppTypography.typeTitle
                        .merge(AppTypography.tabular)
                        .copyWith(color: scheme.textPrimary),
                  )
                : (isActive
                      ? Container(width: 2, height: 26, color: scheme.primary)
                      : const SizedBox.shrink()),
          ),
        ),
      );
    }

    return Semantics(
      label:
          'Verification code, ${code.length} of ${CodeInput.length} digits entered',
      textField: true,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // The real field: invisible, but focusable and the size of the
          // row so a tap anywhere on the boxes focuses it.
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                enabled: widget.enabled,
                autofocus: widget.autofocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(CodeInput.length),
                ],
                showCursor: false,
                enableInteractiveSelection: true,
                onChanged: _onChanged,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  counterText: '',
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: ExcludeSemantics(
              child: Row(
                children: [for (var i = 0; i < CodeInput.length; i++) box(i)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
