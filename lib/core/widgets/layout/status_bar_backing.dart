import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_spacing.dart';
import '../../theme/theme_provider.dart';

/// For pages that scroll under the status bar: once [child] is scrolled, a
/// solid background sits behind the clock and battery and softens out over
/// 16pt below, so passing content never clashes with them. Hidden at the
/// top so tinted panels show as drawn.
class StatusBarBacking extends ConsumerStatefulWidget {
  final Widget child;
  const StatusBarBacking({super.key, required this.child});

  @override
  ConsumerState<StatusBarBacking> createState() => _StatusBarBackingState();
}

class _StatusBarBackingState extends ConsumerState<StatusBarBacking> {
  final _scrolled = ValueNotifier(false);

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = ref.watch(activeColorSchemeProvider).background;
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.depth == 0) _scrolled.value = n.metrics.pixels > 4;
            return false;
          },
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top + AppSpacing.space4,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: _scrolled,
              builder: (context, scrolled, child) => AnimatedOpacity(
                opacity: scrolled ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: child,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, top / (top + AppSpacing.space4), 1],
                    colors: [bg, bg, bg.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
