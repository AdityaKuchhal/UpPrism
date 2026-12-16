import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/theme_provider.dart';

/// For pages that scroll under the status bar: once [child] is scrolled, a
/// frosted strip (blur plus background tint) sits behind the clock and
/// battery so passing content never clashes with them. Opaque under high
/// contrast. Hidden at the top so tinted panels show as drawn.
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
    final solid = MediaQuery.highContrastOf(context);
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
          height: top,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: _scrolled,
              builder: (context, scrolled, child) => AnimatedOpacity(
                opacity: scrolled ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: child,
              ),
              child: solid
                  ? ColoredBox(color: bg)
                  : ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                        // Light tint so the colour underneath carries
                        // through, like the system bars.
                        child: ColoredBox(color: bg.withValues(alpha: 0.45)),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
