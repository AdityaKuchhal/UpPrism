import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_typography.dart';

/// A capsule you press and hold to confirm. A fill sweeps left to right
/// while held, with a light tick each quarter; let go early and it drains
/// back. Completing the hold calls [onConfirmed] once.
///
/// Screen readers get a plain button: a double-tap calls [onConfirmed]
/// directly, since holding is awkward there. Only use it where the next
/// step confirms again (deleting the account asks for the password).
class HoldToConfirmButton extends StatefulWidget {
  final String label;
  final String semanticLabel;
  final VoidCallback onConfirmed;

  /// Text and fill colour.
  final Color color;

  /// The capsule's resting fill and border.
  final Color background;
  final Color border;

  final Duration holdDuration;

  const HoldToConfirmButton({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.onConfirmed,
    required this.color,
    required this.background,
    required this.border,
    this.holdDuration = const Duration(milliseconds: 1500),
  });

  @override
  State<HoldToConfirmButton> createState() => _HoldToConfirmButtonState();
}

class _HoldToConfirmButtonState extends State<HoldToConfirmButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fill =
      AnimationController(
          vsync: this,
          duration: widget.holdDuration,
          // Drains twice as fast as it fills.
          reverseDuration: widget.holdDuration ~/ 2,
        )
        ..addListener(_tick)
        ..addStatusListener(_status);

  int _quarter = 0;
  bool _holding = false;

  void _tick() {
    final q = (_fill.value * 4).floor();
    if (_holding && q > _quarter && q < 4) HapticFeedback.selectionClick();
    _quarter = q;
  }

  void _status(AnimationStatus s) {
    if (s != AnimationStatus.completed || !_holding) return;
    _holding = false;
    HapticFeedback.heavyImpact();
    widget.onConfirmed();
    _fill.value = 0;
    _quarter = 0;
  }

  void _down(PointerDownEvent _) {
    _holding = true;
    HapticFeedback.lightImpact();
    _fill.forward();
  }

  void _up([PointerEvent? _]) {
    if (!_holding) return;
    _holding = false;
    _fill.reverse();
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      excludeSemantics: true,
      onTap: widget.onConfirmed,
      child: Listener(
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: widget.background,
              shape: StadiumBorder(side: BorderSide(color: widget.border)),
            ),
            child: ClipPath(
              clipper: const ShapeBorderClipper(shape: StadiumBorder()),
              child: AnimatedBuilder(
                animation: _fill,
                builder: (context, child) => Stack(
                  children: [
                    Positioned.fill(
                      child: FractionallySizedBox(
                        alignment: AlignmentDirectional.centerStart,
                        widthFactor: _fill.value,
                        child: ColoredBox(
                          color: widget.color.withValues(alpha: 0.16),
                        ),
                      ),
                    ),
                    child!,
                  ],
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      style: AppTypography.typeBodyStrong.copyWith(
                        fontSize: 16,
                        color: widget.color,
                      ),
                    ),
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
