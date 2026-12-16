import 'package:flutter/material.dart';

import '../theme/app_motion.dart';

/// The selection pill behind a row of [count] equal slots. On a change it
/// glides: the front edge sets off first and the back edge catches up
/// later, so the pill stretches toward the new slot and settles into it.
/// A change mid-glide starts from where the pill is. Instant with Reduce
/// Motion. Put it in a Positioned.fill under the row.
class GlidePill extends StatefulWidget {
  final int index;
  final int count;
  final Widget child;

  const GlidePill({
    super.key,
    required this.index,
    required this.count,
    required this.child,
  });

  @override
  State<GlidePill> createState() => _GlidePillState();
}

class _GlidePillState extends State<GlidePill>
    with SingleTickerProviderStateMixin {
  // Front edge: quick off the mark. Back edge: waits, then catches up.
  static const _front = Interval(0, 0.7, curve: Curves.easeOutCubic);
  static const _back = Interval(0.25, 1, curve: Curves.easeInOutCubic);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.glide,
    value: 1,
  );

  // Edges in slot units: where the glide started and where it ends.
  late double _fromLeft = widget.index.toDouble();
  late double _fromRight = widget.index + 1.0;
  late int _to = widget.index;

  @override
  void didUpdateWidget(GlidePill old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    // Start from where the pill is now, on its way to the old target.
    final (left, right) = _edges();
    _fromLeft = left;
    _fromRight = right;
    _to = widget.index;
    if (AppMotion.isReduced(context)) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  (double, double) _edges() {
    final toLeft = _to.toDouble();
    final toRight = toLeft + 1;
    final right = toLeft > _fromLeft;
    final t = _c.value;
    final leftT = (right ? _back : _front).transform(t);
    final rightT = (right ? _front : _back).transform(t);
    return (
      _fromLeft + (toLeft - _fromLeft) * leftT,
      _fromRight + (toRight - _fromRight) * rightT,
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final slot = box.maxWidth / widget.count;
        return AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) {
            final (left, right) = _edges();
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
