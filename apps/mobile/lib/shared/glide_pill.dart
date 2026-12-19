import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'haptics.dart';
import 'motion.dart';
import 'segmented_look.dart';

/// The one gliding pill of the app: every single-choice tab or segment control (the dock, the side rail, segmented
/// switches) draws its selected fill with this, so they all move the same way. The pill is ONE shape that glides from
/// the old segment to the new one on a critically damped spring, stretches a little mid-travel, and can be dragged
/// (scrubbed) along the row with rubber banding and a haptic tick per segment; the choice changes on release.
///
/// The caller draws the labels in [builder] (they stay put, the selected one just changes colour) and the pill look in
/// [pill] (any widget that fills its box). Segments are equal parts of the control's length along [axis], unless
/// [weights] (horizontal only) give them unequal shares; the caller's `builder` must lay its segments out with the
/// same shares (`Expanded(flex: ...)`), and the pill glides between the measured edges.
///
/// Rules (`docs/guidelines/design.md`, motion): no first-build glide (the pill starts on [index]); a change from outside
/// glides too; [Motion.reduced] makes every move instant; the pill sits in its own [RepaintBoundary] so a glide
/// repaints only the pill and the labels. Taps belong to the segments in [builder] (they call the caller's own change
/// handler); [onSelect] is only for a scrub released on a segment.
class GlideSegments extends StatefulWidget {
  const GlideSegments({
    super.key,
    required this.count,
    required this.index,
    required this.onSelect,
    this.pill,
    this.pillBuilder,
    required this.builder,
    this.axis = Axis.horizontal,
    this.scrub = true,
    this.enabled = true,
    this.weights,
  });

  /// Relative widths of the segments (horizontal only, `count` entries, all above 0); null means equal parts.
  final List<double>? weights;

  /// Number of segments.
  final int count;

  /// The selected segment.
  final int index;

  /// A scrub was released over this segment (not called for taps, and not when it is the current one).
  final ValueChanged<int> onSelect;

  /// The look of the pill; fills the box the glide gives it. Leave both this and [pillBuilder] out for the shared
  /// segmented thumb ([SegmentedLook.thumbPill]): one selected look for every single-choice control (audit H13).
  final Widget? pill;

  /// The look of the pill when it depends on the segment shown under it (a tint that follows the lit label): gets the
  /// same `shown` index as [builder], so pill and label colour always match. Wins over [pill].
  final Widget Function(BuildContext context, int shown)? pillBuilder;

  /// The segments. [shown] is the segment to draw as selected: the real one, or the one under the pill while scrubbing.
  final Widget Function(BuildContext context, int shown) builder;

  final Axis axis;

  /// Press and drag moves the pill. Off for a control with no room for it (the side rail's column).
  final bool scrub;

  /// False ignores a scrub (the taps are the caller's).
  final bool enabled;

  /// Finds the pill in tests.
  static const pillKey = ValueKey('glide-pill');

  // Critically damped (damping ratio 1 = 2 * sqrt(420)): a tap has no momentum, so the pill settles without bouncing.
  static const spring = SpringDescription(mass: 1, stiffness: 420, damping: 41);

  @override
  State<GlideSegments> createState() => _GlideSegmentsState();
}

class _GlideSegmentsState extends State<GlideSegments> with SingleTickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());
  late double _from = widget.index.toDouble();

  /// A finger is scrubbing the pill. The choice only changes on release.
  bool _dragging = false;

  /// Segment under the pill while scrubbing, so its label lights up.
  int? _preview;

  /// Where on the pill the finger grabbed it (px), kept so the pill does not jump under the finger.
  double _grab = 0;

  @override
  void didUpdateWidget(GlideSegments old) {
    super.didUpdateWidget(old);
    if (_dragging && (!widget.enabled || !widget.scrub)) {
      // The gesture detector is gone, so no end or cancel will come: drop the scrub and rest on the real selection.
      _dragging = false;
      _preview = null;
      _from = _pos.value;
      _animateTo(widget.index.toDouble(), 0);
      return;
    }
    if (old.index == widget.index) return;
    if (_dragging) return; // the release settles on the real index (see _dragEnd)
    _from = _pos.value;
    _animateTo(widget.index.toDouble(), _pos.velocity);
  }

  void _animateTo(double to, double velocity) {
    if (Motion.reduced(context)) {
      _pos.value = to;
    } else {
      _pos.animateWith(SpringSimulation(GlideSegments.spring, _pos.value, to, velocity));
    }
  }

  int _nearest(double p) => p.round().clamp(0, widget.count - 1);

  /// Segment edges in px (count + 1 entries, left to right in segment order), set at every build.
  List<double> _edges = const [0, 1];

  /// Where position [p] (fractional, may lie outside 0..count-1) starts along the control; beyond either end it
  /// continues at the width of the end segment.
  double _edgeAt(double p) {
    final n = widget.count;
    if (p <= 0) return _edges[0] + p * (_edges[1] - _edges[0]);
    if (p >= n) return _edges[n] + (p - n) * (_edges[n] - _edges[n - 1]);
    final i = p.floor();
    return _edges[i] + (p - i) * (_edges[i + 1] - _edges[i]);
  }

  /// Centre of the pill at position [p].
  double _centreAt(double p) => (_edgeAt(p) + _edgeAt(p + 1)) / 2;

  /// The position whose pill centre is at [x] (inverse of [_centreAt], which only ever grows).
  double _posForCentre(double x) {
    var lo = -3.0, hi = widget.count + 2.0;
    for (var i = 0; i < 32; i++) {
      final mid = (lo + hi) / 2;
      if (_centreAt(mid) < x) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  /// Right to left: the segments (and the pill) run from the right edge.
  bool _rtl = false;

  /// A point along the control, in segment order (mirrored under RTL).
  double _along(Offset o, double seg) {
    if (widget.axis != Axis.horizontal) return o.dy;
    return _rtl ? _edges.last - o.dx : o.dx;
  }

  /// A velocity along the control, in segment order.
  double _alongVelocity(Offset v) {
    if (widget.axis != Axis.horizontal) return v.dy;
    return _rtl ? -v.dx : v.dx;
  }

  void _dragStart(DragStartDetails d, double seg) {
    _pos.stop();
    _from = _pos.value;
    final centre = _centreAt(_pos.value);
    final at = _along(d.localPosition, seg);
    // Grabbing the pill keeps the offset; grabbing elsewhere centres it.
    _grab = (at - centre).abs() <= (_edgeAt(_pos.value + 1) - _edgeAt(_pos.value)) / 2 ? centre - at : 0;
    setState(() {
      _dragging = true;
      _preview = _nearest(_pos.value);
    });
    Haptics.select();
  }

  void _dragUpdate(DragUpdateDetails d, double seg) {
    final max = (widget.count - 1).toDouble();
    // 1:1 inside the control; a little resistance past either end.
    var p = _posForCentre(_along(d.localPosition, seg) + _grab);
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

  void _dragEnd(DragEndDetails d, double seg) {
    // Land where the throw is heading (exponential-decay projection), then hand the finger's velocity to the spring
    // so there is no seam.
    final v = _alongVelocity(d.velocity.pixelsPerSecond) / seg; // segments per second
    const rate = 0.99;
    final projected = _pos.value + v * rate / (1 - rate) / 1000;
    final target = _nearest(projected);
    _from = _pos.value;
    setState(() {
      _dragging = false;
      _preview = null;
    });
    _animateTo(target.toDouble(), v);
    if (target != widget.index) widget.onSelect(target);
    // The caller may refuse the choice, or the real selection may have changed from outside during the drag: once the
    // frame is built, rest on the real index, not on the scrub target.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dragging || widget.index == target) return;
      _from = _pos.value;
      _animateTo(widget.index.toDouble(), 0);
    });
  }

  void _dragCancel() {
    if (!_dragging) return;
    _from = _pos.value;
    setState(() {
      _dragging = false;
      _preview = null;
    });
    _animateTo(widget.index.toDouble(), 0);
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final horizontal = widget.axis == Axis.horizontal;
    _rtl = horizontal && Directionality.of(context) == TextDirection.rtl;
    final rtl = _rtl;
    return LayoutBuilder(
      builder: (context, box) {
        final extent = horizontal ? box.maxWidth : box.maxHeight;
        final w = widget.weights;
        final weighted = horizontal && w != null && w.length == widget.count && extent.isFinite;
        final sum = weighted ? w.fold<double>(0, (a, b) => a + b) : 0.0;
        final seg = extent / widget.count;
        _edges = [
          for (var i = 0; i <= widget.count; i++)
            weighted ? extent * w.take(i).fold<double>(0, (a, b) => a + b) / sum : seg * i,
        ];
        final shown = _preview ?? widget.index;
        final content = widget.builder(context, shown);
        final look = widget.pillBuilder?.call(context, shown) ?? widget.pill ?? SegmentedLook.thumbPill(context);
        final stack = AnimatedBuilder(
          animation: _pos,
          builder: (context, child) {
            final p = _pos.value;
            final to = widget.index.toDouble();
            final span = (to - _from).abs();
            // 0 at rest, 1 mid-flight: the pill stretches, then settles.
            var travel = span < 0.001 ? 0.0 : math.sin(math.pi * ((p - _from).abs() / span).clamp(0.0, 1.0));
            var stretch = 18 * travel * math.min(span, 2) / 2 + 6 * travel;
            if (_dragging) {
              // Held: the pill swells slightly, like glass under the finger.
              travel = 1;
              stretch = 12;
            }
            final pill = Positioned(
              key: GlideSegments.pillKey,
              left: horizontal ? (rtl ? null : _edgeAt(p) - stretch / 2) : travel * 2,
              right: horizontal ? (rtl ? _edgeAt(p) - stretch / 2 : null) : travel * 2,
              top: horizontal ? travel * 2 : p * seg - stretch / 2,
              bottom: horizontal ? travel * 2 : null,
              width: horizontal ? _edgeAt(p + 1) - _edgeAt(p) + stretch : null,
              height: horizontal ? null : seg + stretch,
              child: look,
            );
            return Stack(
              clipBehavior: Clip.none,
              // The labels size the box; the pill sits under them in its own layer, so the glide repaints the pill
              // and the labels only, not what is around them.
              children: [Positioned.fill(child: RepaintBoundary(child: Stack(clipBehavior: Clip.none, children: [pill]))), child!],
            );
          },
          child: content,
        );
        if (!widget.scrub || !widget.enabled || !seg.isFinite) return stack;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (d) => _dragStart(d, seg),
          onHorizontalDragUpdate: (d) => _dragUpdate(d, seg),
          onHorizontalDragEnd: (d) => _dragEnd(d, seg),
          onHorizontalDragCancel: _dragCancel,
          child: stack,
        );
      },
    );
  }
}
