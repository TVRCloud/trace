import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../theme/tokens.dart';
import '../haptics.dart';
import '../motion.dart';
import 'dock_tab.dart';
import 'dock_tab_button.dart';

/// The four tab icons inside the glass, the selected one on a soft lens that glides to the next on a spring and
/// stretches while it travels. Press and drag scrubs the lens; the tab changes on release.
class DockTabs extends StatefulWidget {
  const DockTabs({super.key, required this.index, required this.reviewCount, required this.onSelect});
  final int index;
  final int reviewCount;
  final ValueChanged<int> onSelect;

  /// The lens is as tall as the room inside the capsule's padding.
  static const lensHeight = 52.0;

  @override
  State<DockTabs> createState() => _DockTabsState();
}

class _DockTabsState extends State<DockTabs> with SingleTickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());
  late double _from = widget.index.toDouble();

  /// A finger is scrubbing the lens. The tab only changes on release.
  bool _dragging = false;

  /// Tab under the lens while scrubbing, so its icon lights up.
  int? _preview;

  /// Where on the lens the finger grabbed it (px), kept so the lens does not jump under the finger.
  double _grab = 0;

  // Critically damped (damping ratio 1 = 2 * sqrt(420)): a tap has no momentum, so the lens settles without bouncing.
  static const _spring = SpringDescription(mass: 1, stiffness: 420, damping: 41);

  @override
  void didUpdateWidget(DockTabs old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = _pos.value;
    final to = widget.index.toDouble();
    if (Motion.reduced(context)) {
      _pos.value = to;
    } else {
      _pos.animateWith(SpringSimulation(_spring, _pos.value, to, _pos.velocity));
    }
  }

  int _nearest(double p) => p.round().clamp(0, dockTabs.length - 1);

  void _dragStart(DragStartDetails d, double tabW) {
    _pos.stop();
    final lensCentre = (_pos.value + 0.5) * tabW;
    // Grabbing the lens keeps the offset; grabbing elsewhere centres it.
    _grab = (d.localPosition.dx - lensCentre).abs() <= tabW / 2 ? lensCentre - d.localPosition.dx : 0;
    setState(() {
      _dragging = true;
      _preview = _nearest(_pos.value);
    });
    Haptics.select();
  }

  void _dragUpdate(DragUpdateDetails d, double tabW) {
    final max = (dockTabs.length - 1).toDouble();
    // 1:1 inside the bar; a little resistance past either end.
    var p = (d.localPosition.dx + _grab) / tabW - 0.5;
    if (p < 0) p = -_rubber(-p);
    if (p > max) p = max + _rubber(p - max);
    _pos.value = p;
    final near = _nearest(p);
    if (near != _preview) {
      Haptics.select();
      setState(() => _preview = near);
    }
  }

  /// Progressive resistance: the further past the end, the less it follows.
  double _rubber(double over) => 0.35 * (1 - 1 / (over * 1.6 + 1));

  void _dragEnd(DragEndDetails d, double tabW) {
    // Land where the throw is heading (exponential-decay projection), then hand the finger's velocity to the spring
    // so there is no seam.
    final v = d.velocity.pixelsPerSecond.dx / tabW; // tabs per second
    const rate = 0.99;
    final projected = _pos.value + v * rate / (1 - rate) / 1000;
    final target = _nearest(projected);
    _from = _pos.value;
    setState(() {
      _dragging = false;
      _preview = null;
    });
    if (Motion.reduced(context)) {
      _pos.value = target.toDouble();
    } else {
      _pos.animateWith(SpringSimulation(_spring, _pos.value, target.toDouble(), v));
    }
    if (target != widget.index) widget.onSelect(target);
  }

  void _dragCancel() {
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      _preview = null;
    });
    if (Motion.reduced(context)) {
      _pos.value = widget.index.toDouble();
    } else {
      _pos.animateWith(SpringSimulation(_spring, _pos.value, widget.index.toDouble(), 0));
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final light = context.brightness == Brightness.light;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Tab bar',
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.dockPad),
        child: LayoutBuilder(
          builder: (context, box) {
            final tabW = box.maxWidth / dockTabs.length;
            return AnimatedBuilder(
              animation: _pos,
              builder: (context, _) {
                final p = _pos.value;
                final to = widget.index.toDouble();
                final span = (to - _from).abs();
                // 0 at rest, 1 mid-flight: the lens stretches, then settles.
                var travel = span < 0.001 ? 0.0 : math.sin(math.pi * ((p - _from).abs() / span).clamp(0.0, 1.0));
                var stretch = 18 * travel * math.min(span, 2) / 2 + 6 * travel;
                if (_dragging) {
                  // Held: the lens swells slightly, like glass under the finger.
                  travel = 1;
                  stretch = 12;
                }
                return GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart: (d) => _dragStart(d, tabW),
                  onHorizontalDragUpdate: (d) => _dragUpdate(d, tabW),
                  onHorizontalDragEnd: (d) => _dragEnd(d, tabW),
                  onHorizontalDragCancel: _dragCancel,
                  child: SizedBox(
                    height: DockTabs.lensHeight,
                    // Own layer: the glide repaints the lens and icons only, not the dock's glass around them.
                    child: RepaintBoundary(
                      child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: p * tabW - stretch / 2,
                          top: travel * 2,
                          bottom: travel * 2,
                          width: tabW + stretch,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(AppRadii.pill),
                              color: light ? c.ink.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.14),
                            ),
                            // The faint inset highlight: light pooling at the lens's top edge.
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(AppRadii.pill),
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.center,
                                  colors: [
                                    Colors.white.withValues(alpha: light ? 0.45 : 0.1),
                                    Colors.white.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        for (final (i, t) in dockTabs.indexed)
                          Positioned(
                            left: i * tabW,
                            top: 0,
                            bottom: 0,
                            width: tabW,
                            child: DockTabButton(
                              label: t.label,
                              icon: i == (_preview ?? widget.index) ? t.selected : t.icon,
                              selected: i == (_preview ?? widget.index),
                              badge: tabBadgeText(t.label, widget.reviewCount),
                              semantics: tabSemantics(t.label, widget.reviewCount),
                              onTap: () => widget.onSelect(i),
                            ),
                          ),
                      ],
                    ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
