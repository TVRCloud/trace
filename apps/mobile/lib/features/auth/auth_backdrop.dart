import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Spacing of the dot grid, in logical pixels.
const authGridStep = 10.0;

/// The dark look's ground: graphite with warm ember light high on the right, cool slate light low on the left and an
/// even grid of faint dots (white at 7%) over it. A regular grid, not random grain. Fills whatever it is given.
class AuthBackdrop extends StatelessWidget {
  const AuthBackdrop({super.key});

  @override
  Widget build(BuildContext context) =>
      const ExcludeSemantics(child: IgnorePointer(child: SizedBox.expand(child: CustomPaint(painter: _BackdropPainter()))));
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(w * 0.3, h), [AppGradients.hero[0], AppFixed.nearBlack]),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * 1.05, h * 0.08),
          w * 0.95,
          [AppFixed.glowEmber.withValues(alpha: 0.5), AppFixed.glowEmber.withValues(alpha: 0)],
        ),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-w * 0.15, h * 0.62),
          w * 0.9,
          [AppFixed.glowSlate.withValues(alpha: 0.35), AppFixed.glowSlate.withValues(alpha: 0)],
        ),
    );
    final dots = <Offset>[
      for (var y = authGridStep / 2; y < h; y += authGridStep)
        for (var x = authGridStep / 2; x < w; x += authGridStep) Offset(x, y),
    ];
    canvas.drawPoints(
      ui.PointMode.points,
      dots,
      Paint()
        ..color = AppFixed.white.withValues(alpha: 0.07)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => false;
}
