import 'package:flutter/material.dart';

import '../../shared/haptics.dart';
import '../../shared/motion.dart';

/// Pages a month at a time. The content follows the finger 1:1 while it is
/// dragged; on release it commits when the throw (position plus a little
/// momentum) passes about a quarter of the width, otherwise it settles back.
/// A committed swipe slides the old month out the way the finger went and the
/// new one in from the opposite edge, so the direction of travel reads as
/// time. It can be grabbed again mid-flight, and collapses to an instant
/// change under "remove animations". [MonthSwipeState.go] does the same
/// thing from the chevron buttons.
class MonthSwipe extends StatefulWidget {
  const MonthSwipe({super.key, required this.onShift, required this.child});

  /// Called once, at the moment the old month is gone: -1 previous, +1 next.
  final void Function(int direction) onShift;
  final Widget child;

  @override
  State<MonthSwipe> createState() => MonthSwipeState();
}

class MonthSwipeState extends State<MonthSwipe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  double _dx = 0;
  double _opacity = 1;
  int _token = 0;

  double get _width => context.size?.width ?? MediaQuery.sizeOf(context).width;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _animate(
    double from,
    double to,
    double fromOpacity,
    double toOpacity,
    Duration d,
    Curve curve,
    VoidCallback done,
  ) {
    final token = ++_token;
    _c.stop();
    _c.duration = d;
    final curved = CurvedAnimation(parent: _c, curve: curve);
    void tick() {
      if (token != _token) return;
      setState(() {
        _dx = from + (to - from) * curved.value;
        _opacity = fromOpacity + (toOpacity - fromOpacity) * curved.value;
      });
    }

    _c.removeListener(tick);
    _c.addListener(tick);
    _c.forward(from: 0).whenComplete(() {
      _c.removeListener(tick);
      if (token == _token) done();
    });
  }

  /// Moves one month in [direction] (-1 previous, +1 next) with the slide.
  void go(int direction, {double velocity = 0}) {
    Haptics.select();
    if (Motion.reduced(context)) {
      widget.onShift(direction);
      setState(() {
        _dx = 0;
        _opacity = 1;
      });
      return;
    }
    final w = _width;
    final out = -direction * w * 0.55;
    _animate(
      _dx,
      out,
      _opacity,
      0,
      const Duration(milliseconds: 170),
      Curves.easeIn,
      () {
        widget.onShift(direction);
        // The next month arrives from the opposite edge.
        _animate(
          direction * w * 0.3,
          0,
          0,
          1,
          const Duration(milliseconds: 380),
          Motion.settle,
          () {},
        );
      },
    );
  }

  void _settleBack() {
    _animate(
      _dx,
      0,
      _opacity,
      1,
      Motion.of(context, const Duration(milliseconds: 320)),
      Motion.settle,
      () {
        setState(() {
          _dx = 0;
          _opacity = 1;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) {
        // Grab whatever is in flight where it is.
        _token++;
        _c.stop();
      },
      onHorizontalDragUpdate: (d) => setState(() {
        _dx += d.delta.dx;
        _opacity = (1 - (_dx.abs() / (w * 0.9))).clamp(0.35, 1.0);
      }),
      onHorizontalDragEnd: (d) {
        final thrown = _dx + d.velocity.pixelsPerSecond.dx * 0.12;
        if (thrown.abs() > w * 0.25) {
          go(thrown < 0 ? 1 : -1);
        } else {
          _settleBack();
        }
      },
      onHorizontalDragCancel: _settleBack,
      child: Opacity(
        opacity: _opacity,
        child: Transform.translate(offset: Offset(_dx, 0), child: widget.child),
      ),
    );
  }
}
