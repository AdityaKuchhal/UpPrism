import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/app_motion.dart';

/// The selection pill on a spring: it slides to the new slot, overshoots
/// it a little and settles back; at either end it squashes instead. A tap mid-slide carries on from the
/// pill's current speed. Instant with Reduce Motion. Put it in a
/// Positioned.fill under a row of [count] equal slots.
class SpringPill extends StatefulWidget {
  final int index;
  final int count;
  final Widget child;

  const SpringPill({
    super.key,
    required this.index,
    required this.count,
    required this.child,
  });

  @override
  State<SpringPill> createState() => _SpringPillState();
}

class _SpringPillState extends State<SpringPill>
    with SingleTickerProviderStateMixin {
  // About 4% overshoot, settled in roughly 350ms.
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 320,
    ratio: 0.72,
  );

  // Position in slots.
  late final AnimationController _x = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  @override
  void didUpdateWidget(SpringPill old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    final to = widget.index.toDouble();
    if (AppMotion.isReduced(context)) {
      _x.value = to;
      return;
    }
    _x.animateWith(SpringSimulation(_spring, _x.value, to, _x.velocity));
  }

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final slot = box.maxWidth / widget.count;
        return AnimatedBuilder(
          animation: _x,
          child: widget.child,
          builder: (context, child) {
            // Overshoot past either end squashes the pill against the
            // wall instead of pushing it out of the bar, where it was
            // clipped.
            final x = _x.value;
            final left = x.clamp(0.0, widget.count - 1.0);
            final right = (x + 1).clamp(1.0, widget.count.toDouble());
            return Stack(
              children: [
                Positioned(
                  left: left * slot,
                  width: (right - left) * slot,
                  top: 0,
                  bottom: 0,
                  child: child!,
                ),
              ],
            );
          },
        );
      },
    );
  }
}
