import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/theme_provider.dart';

/// For pages that scroll under the status bar: once [child] is scrolled, a
/// frosted strip (blur plus background tint) sits behind the clock and
/// battery so passing content never clashes with them, fading out just
/// below. Opaque under high contrast. Hidden at the top so tinted panels
/// show as drawn.
class StatusBarBacking extends ConsumerStatefulWidget {
  final Widget child;
  const StatusBarBacking({super.key, required this.child});

  @override
  ConsumerState<StatusBarBacking> createState() => _StatusBarBackingState();
}

/// How far below the status bar the backing fades out.
const _fade = 20.0;

/// Background at [alpha] behind the status bar, fading to clear over
/// [_fade] below it.
Widget _tint(Color bg, double top, double alpha) => DecoratedBox(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: [0, top / (top + _fade), 1],
      colors: [
        bg.withValues(alpha: alpha),
        bg.withValues(alpha: alpha),
        bg.withValues(alpha: 0),
      ],
    ),
  ),
);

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
          height: top + _fade,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: _scrolled,
              builder: (context, scrolled, child) => AnimatedOpacity(
                opacity: scrolled ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: child,
              ),
              child: solid
                  ? _tint(bg, top, 1)
                  : Stack(
                      children: [
                        // Blur steps down over the fade so there is no hard
                        // edge: light over the whole strip, more above it.
                        for (final (h, sigma) in [
                          (top + _fade, 2.0),
                          (top + _fade * 0.75, 3.0),
                          (top + _fade * 0.5, 4.0),
                          (top + _fade * 0.25, 6.0),
                          (top, 16.0),
                        ])
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: h,
                            child: ClipRect(
                              child: BackdropFilter(
                                filter: ImageFilter.blur(
                                  sigmaX: sigma,
                                  sigmaY: sigma,
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        Positioned.fill(child: _tint(bg, top, 0.45)),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
