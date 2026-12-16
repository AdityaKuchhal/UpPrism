import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/theme_provider.dart';

/// For pages that scroll under the status bar: a solid strip in the top
/// panels' colour behind the clock and battery, so passing content never
/// clashes with them. It matches the panels, so it can't be seen at rest.
class StatusBarBacking extends ConsumerWidget {
  final Widget child;
  const StatusBarBacking({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = ref.watch(activeColorSchemeProvider).surfaceSoft;
    return Stack(
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top,
          child: IgnorePointer(child: ColoredBox(color: color)),
        ),
      ],
    );
  }
}
