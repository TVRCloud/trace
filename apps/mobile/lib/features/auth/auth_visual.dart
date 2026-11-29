import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'auth_widgets.dart';

const _stage = 250.0;
const _bars = [0.4, 0.65, 0.3, 0.8, 1.0, 0.55];
const _tallest = 4;

/// The picture above the form on the "sheet" look: a tilted graphite "spent this month" card with ember rings pulsing
/// out behind it. Decorative (hidden from screen readers); the rings hold still under "remove animations". Shrinks to
/// the room it gets, so a short phone or a big font never overflows it.
class AuthVisual extends StatefulWidget {
  const AuthVisual({super.key});

  @override
  State<AuthVisual> createState() => _AuthVisualState();
}

class _AuthVisualState extends State<AuthVisual> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = Motion.reduced(context);
    if (reduced) {
      _t.stop();
      _started = false;
    } else if (!_started) {
      _t.repeat();
      _started = true;
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox.square(
            dimension: _stage,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(child: CustomPaint(painter: _RingsPainter(_t))),
                ),
                Transform.rotate(angle: -4 * math.pi / 180, child: const _SpendCard()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 3; i++) {
      final p = (t.value + i / 3) % 1;
      canvas.drawCircle(
        size.center(Offset.zero),
        70 + p * 55,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = AppFixed.glowEmber.withValues(alpha: (1 - p) * 0.4),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => false;
}

class _SpendCard extends StatelessWidget {
  const _SpendCard();

  @override
  Widget build(BuildContext context) {
    // A picture, not content: it keeps its size whatever the font setting.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(AppSpace.gutter),
        decoration: ShapeDecoration(
          gradient: LinearGradient(colors: AppGradients.hero, begin: Alignment.topLeft, end: Alignment.bottomRight),
          shape: squircle(AppRadii.lg, side: BorderSide(color: AppFixed.white.withValues(alpha: 0.08))),
          shadows: [
            BoxShadow(color: AppFixed.nearBlack.withValues(alpha: 0.25), blurRadius: 30, offset: const Offset(0, 18)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Spent this month',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AppGradients.heroInk2),
            ),
            const SizedBox(height: 2),
            Text('₹23,450', style: moneyStyle(context, size: 30, color: AppGradients.heroInk)),
            const SizedBox(height: AppSpace.m),
            SizedBox(
              height: 40,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < _bars.length; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(
                      child: FractionallySizedBox(
                        heightFactor: _bars[i],
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: i == _tallest ? AppFixed.glowEmber : AppFixed.white.withValues(alpha: 0.18),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
