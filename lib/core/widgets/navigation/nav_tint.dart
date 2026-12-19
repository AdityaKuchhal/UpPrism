import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Tells the glass tab bar when a coloured surface (a filled green card)
/// sits behind it, so the selected tab can switch to white there and stay
/// brand green over the light pages.
///
/// Wrap coloured surfaces in [NavTintSurface]. The shell calls [recheck]
/// whenever something scrolls or the tab changes, and listens to
/// [overColour].
class NavTint {
  NavTint._();

  static final overColour = ValueNotifier<bool>(false);
  static final _surfaces = <_NavTintSurfaceState>{};
  static Rect _bar = Rect.zero;
  static bool _scheduled = false;

  /// Where the bar sits on screen, in global coordinates.
  static void setBarRect(Rect rect) {
    if (rect == _bar) return;
    _bar = rect;
    recheck();
  }

  /// Checks again after the current frame, once layout has settled.
  /// Repeated calls within one frame collapse into one check.
  static void recheck() {
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      overColour.value = _anyBehindBar();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  static bool _anyBehindBar() {
    if (_bar.isEmpty) return false;
    for (final s in _surfaces) {
      final rect = s._globalRect();
      if (rect != null && rect.overlaps(_bar)) return true;
    }
    return false;
  }
}

/// Marks its child as a coloured surface for [NavTint].
class NavTintSurface extends StatefulWidget {
  final Widget child;

  const NavTintSurface({super.key, required this.child});

  @override
  State<NavTintSurface> createState() => _NavTintSurfaceState();
}

class _NavTintSurfaceState extends State<NavTintSurface> {
  @override
  void initState() {
    super.initState();
    NavTint._surfaces.add(this);
    NavTint.recheck();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Tab switches flip TickerMode on the hidden branches.
    NavTint.recheck();
  }

  @override
  void dispose() {
    NavTint._surfaces.remove(this);
    NavTint.recheck();
    super.dispose();
  }

  /// This surface's rect on screen, or null when it isn't showing (a
  /// hidden tab, or not laid out yet).
  Rect? _globalRect() {
    if (!mounted || !TickerMode.valuesOf(context).enabled) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    // Registers the dependency so didChangeDependencies runs on tab change.
    TickerMode.valuesOf(context);
    return widget.child;
  }
}
