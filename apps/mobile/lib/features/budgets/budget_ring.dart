import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/motion.dart';
import '../../theme/tokens.dart';

/// The month's ring: a track, an arc that sweeps to [value], a soft glow
/// under the arc and a small bright dot at the head. It starts from the previous value when [value] changes.
/// Collapses under "remove animations". The number goes in [child].
class BudgetRing extends StatelessWidget {
  const BudgetRing({
    super.key,
    required this.value,
    required this.color,
    required this.size,
    required this.stroke,
    this.child,
  });
  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: v),
        duration: Motion.of(context, const Duration(milliseconds: 1000)),
        curve: Motion.settle,
        builder: (_, a, child) => CustomPaint(
          painter: _Painter(
            value: a,
            color: color,
            track: c.ink.withValues(alpha: 0.09),
            stroke: stroke,
          ),
          child: Center(child: child),
        ),
        child: child,
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter({
    required this.value,
    required this.color,
    required this.track,
    required this.stroke,
  });
  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect =
        Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, line..color = track);
    if (value <= 0.002) return;
    const start = -math.pi / 2;
    final sweep = math.pi * 2 * value;
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke
        ..color = color.withValues(alpha: 0.38)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.55),
    );
    // A solid arc: it stays vivid at any length and in the headless renderer used for review shots.
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke
        ..color = color,
    );
    if (value < 0.995) {
      final head = start + sweep;
      final r = rect.width / 2;
      final p = rect.center + Offset(math.cos(head), math.sin(head)) * r;
      canvas.drawCircle(
        p,
        stroke * 0.17,
        Paint()..color = Colors.white.withValues(alpha: 0.92),
      );
    }
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.value != value ||
      old.color != color ||
      old.track != track ||
      old.stroke != stroke;
}
