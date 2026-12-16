import 'package:flutter/widgets.dart';

import 'motion.dart';

/// The tab pages, all kept alive (scroll positions and drafts survive a switch), with a shared-axis slide that goes
/// the way the dock's lens goes: to a tab on the right the new page enters from the right while the old one leaves
/// to the left, both visible, shifting [shift] dp and fading, over `Motion.base` on `Motion.enter` (the lens spring
/// settles in about the same time). The first build and the system "remove animations" setting switch at once.
///
/// At rest the visible page has no Opacity or Transform above it (glass inside it never sits under an Opacity
/// layer); the wrappers exist only while a transition runs. Each page is a repaint boundary under a `GlobalKey`, so
/// adding or removing the wrappers never rebuilds its state. Hidden tabs are offstage, take no focus and have their
/// tickers off. Nothing changes size, so no layout shifts.
class TabFlow extends StatefulWidget {
  const TabFlow({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  /// How far a page travels sideways, in logical pixels.
  static const shift = 28.0;

  @override
  State<TabFlow> createState() => _TabFlowState();
}

class _TabFlowState extends State<TabFlow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.base)
    ..addStatusListener(_onStatus);
  late final Animation<double> _in = CurvedAnimation(parent: _c, curve: Motion.enter);
  final _keys = <GlobalKey>[];

  /// The page that is leaving, while a transition runs.
  int? _prev;

  /// Where the two pages of the running transition started, as (opacity, dx). A switch mid-flight starts from what is
  /// on screen at that moment, so nothing pops.
  (double, double)? _enterFrom;
  (double, double)? _leaveFrom;
  double _dir = 1;

  void _onStatus(AnimationStatus s) {
    if (s == AnimationStatus.completed && _prev != null) setState(() => _prev = null);
  }

  /// What page [i] shows right now: (opacity, dx). Pages outside the running transition show fully, or not at all.
  (double, double) _visual(int i, int cur) {
    final prev = _prev;
    if (prev == null) return i == cur ? (1, 0) : (0, 0);
    final t = _in.value;
    if (i == cur) {
      final (o, x) = _enterFrom ?? (0.0, _dir * TabFlow.shift);
      return (o + (1 - o) * t, x * (1 - t));
    }
    if (i == prev) {
      final (o, x) = _leaveFrom ?? (1.0, 0.0);
      // The leaver is mostly gone by the half way mark, so the two never sit on each other for long.
      final fade = 1 - const Interval(0, 0.6, curve: Curves.easeIn).transform(_c.value);
      return (o * fade, x + (-_dir * TabFlow.shift - x) * t);
    }
    return (0, 0);
  }

  @override
  void didUpdateWidget(TabFlow old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    if (Motion.reduced(context)) {
      _c.stop();
      _prev = null;
    } else {
      // Capture what both pages show now (before the new transition replaces it), so they continue from there.
      final leaving = _visual(old.index, old.index);
      // Only a page that is still partly on screen (the old leaver coming back) starts from its current state.
      final entering = _prev == widget.index ? _visual(widget.index, old.index) : null;
      _prev = old.index;
      _dir = (widget.index >= old.index ? 1.0 : -1.0) * (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
      _leaveFrom = leaving;
      _enterFrom = entering;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _wrap(int i, Widget page) {
    return AnimatedBuilder(
      animation: _c,
      child: page,
      builder: (_, child) {
        final (opacity, dx) = _visual(i, widget.index);
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    while (_keys.length < widget.children.length) {
      _keys.add(GlobalKey());
    }
    final cur = widget.index;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          () {
            final visible = i == cur || i == _prev;
            Widget page = RepaintBoundary(
              child: KeyedSubtree(key: _keys[i], child: widget.children[i]),
            );
            if (visible && _prev != null) page = _wrap(i, page);
            return Offstage(
              offstage: !visible,
              child: ExcludeFocus(
                excluding: i != cur,
                child: TickerMode(
                  enabled: i == cur,
                  child: IgnorePointer(ignoring: i != cur, child: page),
                ),
              ),
            );
          }(),
      ],
    );
  }
}
