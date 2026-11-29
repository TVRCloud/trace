import 'package:flutter/material.dart';

import '../../shared/brand_mark.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';

/// Launch splash drawn over the first screen. It opens on exactly what the
/// native launch screen shows (the mark, centred, on the app background),
/// so the hand-off has no jump; then the ring turns once, the name fades
/// up, and the whole thing lifts away to reveal the app already loaded
/// beneath it. Under "remove animations" it is a short cross-fade.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) _c.duration = const Duration(milliseconds: 250);
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static double _seg(double t, double a, double b, [Curve curve = Curves.linear]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final reduced = Motion.reduced(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final v = _c.value;
        final spin = reduced ? 0.0 : _seg(v, 0.05, 0.6, Curves.easeInOutCubic);
        final name = reduced ? 1.0 : _seg(v, 0.12, 0.45, Curves.easeOutCubic);
        final lift = reduced ? 0.0 : _seg(v, 0.68, 1, Curves.easeInCubic);
        final fade = reduced ? v : _seg(v, 0.7, 1, Curves.easeOut);
        return IgnorePointer(
          ignoring: v > 0.7,
          child: Opacity(
            opacity: 1 - fade,
            child: ColoredBox(
              color: c.bg,
              child: Center(
                child: Transform.scale(
                  scale: 1 + lift * 0.35,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandMark(size: 128, ringTurns: spin, shadow: false),
                      const SizedBox(height: AppSpace.l),
                      Opacity(
                        opacity: name,
                        child: Transform.translate(
                          offset: Offset(0, (1 - name) * 10),
                          child: Text(
                            'Expense Companion',
                            style: t.titleLarge?.copyWith(
                              fontSize: 22,
                              letterSpacing: -0.5,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
