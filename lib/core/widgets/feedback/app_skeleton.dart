import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/theme_provider.dart';

const _sweep = Duration(milliseconds: 1500);

/// A loading placeholder shaped like the content it stands in for. A soft
/// highlight sweeps across it — indeterminate, never a fake progress bar.
///
/// Every bone paints the same band in screen space on the same clock, so
/// a whole skeleton screen shimmers as one sheet without a shared parent.
/// With Reduce Motion the bone is static.
class AppSkeleton extends ConsumerStatefulWidget {
  final double width;
  final double height;
  final BorderRadius? borderRadius;

  const AppSkeleton({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.borderRadius,
  });

  /// A round bone, for avatars and icon dots.
  const AppSkeleton.circle({super.key, required double size})
    : width = size,
      height = size,
      borderRadius = const BorderRadius.all(Radius.circular(999));

  @override
  ConsumerState<AppSkeleton> createState() => _AppSkeletonState();
}

class _AppSkeletonState extends ConsumerState<AppSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker = AnimationController(
    vsync: this,
    duration: _sweep,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.isReduced(context)) {
      _ticker.stop();
    } else if (!_ticker.isAnimating) {
      _ticker.repeat();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final reduced = AppMotion.isReduced(context);
    final base = scheme.isDark
        ? scheme.surfaceElevated
        : scheme.border.withValues(alpha: 0.55);
    final shine = scheme.isDark
        ? Color.alphaBlend(
            Colors.white.withValues(alpha: 0.07),
            scheme.surfaceElevated,
          )
        : scheme.border.withValues(alpha: 0.18);
    final radius = widget.borderRadius ?? AppRadius.mdRadius;
    final screen = MediaQuery.sizeOf(context);
    // Aligned so a set width holds inside a stretching column.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: AnimatedBuilder(
          animation: _ticker,
          builder: (context, _) {
            final box = context.findRenderObject() as RenderBox?;
            final origin = box != null && box.hasSize && box.attached
                ? box.localToGlobal(Offset.zero)
                : Offset.zero;
            final phase = reduced
                ? null
                : (DateTime.now().millisecondsSinceEpoch %
                          _sweep.inMilliseconds) /
                      _sweep.inMilliseconds;
            return CustomPaint(
              painter: _BonePainter(
                base: base,
                shine: shine,
                radius: radius,
                origin: origin,
                screen: screen,
                phase: phase,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BonePainter extends CustomPainter {
  final Color base;
  final Color shine;
  final BorderRadius radius;
  final Offset origin;
  final Size screen;

  /// 0..1 through the sweep; null paints the bone flat.
  final double? phase;

  _BonePainter({
    required this.base,
    required this.shine,
    required this.radius,
    required this.origin,
    required this.screen,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = radius.toRRect(Offset.zero & size);
    final paint = Paint()..color = base;
    if (phase != null) {
      // The band crosses the screen left to right, tilted slightly, in
      // screen coordinates so neighbouring bones line up.
      final dx = (phase! * 2 - 1) * screen.width * 1.2;
      final sheet = Rect.fromLTWH(
        -origin.dx + dx,
        -origin.dy,
        screen.width,
        screen.height,
      );
      paint.shader = LinearGradient(
        begin: const Alignment(-1, -0.25),
        end: const Alignment(1, 0.25),
        colors: [base, shine, base],
        stops: const [0.3, 0.5, 0.7],
      ).createShader(sheet);
    }
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_BonePainter old) =>
      old.phase != phase ||
      old.origin != origin ||
      old.base != base ||
      old.shine != shine;
}

/// The white card the real content sits in (surface, translucent edge, xl
/// radius, soft lift in light), holding bones.
class AppSkeletonCard extends ConsumerWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? minHeight;

  const AppSkeletonCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.minHeight,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Container(
      constraints: BoxConstraints(minHeight: minHeight ?? 0),
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: scheme.hairline),
        boxShadow: scheme.isDark ? null : AppShadows.elev1,
      ),
      child: child,
    );
  }
}

/// Lines of text: full-width bones, the last one shorter.
class AppSkeletonLines extends StatelessWidget {
  final int lines;
  final double height;
  final double gap;

  const AppSkeletonLines({
    super.key,
    this.lines = 2,
    this.height = 12,
    this.gap = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < lines; i++) ...[
          if (i > 0) SizedBox(height: gap),
          FractionallySizedBox(
            widthFactor: i == lines - 1 && lines > 1 ? 0.6 : 1,
            child: AppSkeleton(height: height),
          ),
        ],
      ],
    );
  }
}
