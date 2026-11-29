import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// The app mark: a brand-gradient squircle holding an open ring (a spending
/// ring that is never quite full) and a centre dot. Drawn, not an asset, so
/// it stays crisp at any size and the ring can spin. Matches the launcher
/// icon and the native launch screen.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 128, this.ringTurns = 0, this.shadow = true});
  final double size;

  /// Extra rotation of the ring in turns (the splash spins it once).
  final double ringTurns;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final brand = context.colors.brand;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _MarkPainter(brand: brand, turns: ringTurns, shadow: shadow),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.brand, required this.turns, required this.shadow});
  final List<Color> brand;
  final double turns;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.225));
    if (shadow) {
      canvas.drawRRect(
        rr.shift(Offset(0, s * 0.08)),
        Paint()
          ..color = brand[1].withValues(alpha: 0.38)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.12),
      );
    }
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: brand,
        ).createShader(rect),
    );
    void glow(Offset c, double r, Color color) => canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: r)),
    );
    glow(Offset(s * 0.95, 0), s * 0.7, Colors.white.withValues(alpha: 0.3));
    glow(Offset(0, s), s * 0.6, AppFixed.glowViolet.withValues(alpha: 0.5));
    canvas.restore();

    final stroke = s * 0.085;
    final radius = s * 0.27 - stroke / 2;
    final centre = Offset(s / 2, s / 2);
    final white = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final start = (-70 * math.pi / 180) + turns * 2 * math.pi;
    canvas.drawArc(Rect.fromCircle(center: centre, radius: radius), start, 265 * math.pi / 180, false, white);
    canvas.drawCircle(centre, s * 0.05, Paint()..color = Colors.white.withValues(alpha: 0.92));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.turns != turns || old.shadow != shadow || old.brand != brand;
}
