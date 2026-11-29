import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// "Liquid glass" material for the navigation/control layer only (tab bar,
/// nav bar buttons): backdrop blur with a saturation lift, a thin tinted
/// body, a specular rim brighter at the top-left, and a soft inner sheen.
/// Content never sits on glass. Under high contrast it turns opaque.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({super.key, required this.child, this.shape = const StadiumBorder(), this.tint, this.blur = 16});
  final Widget child;
  final OutlinedBorder shape;

  /// Body colour; defaults to the card colour at partial opacity.
  final Color? tint;
  final double blur;

  static const _saturate = <double>[
    1.7, -0.35, -0.35, 0, 0, //
    -0.35, 1.7, -0.35, 0, 0, //
    -0.35, -0.35, 1.7, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final light = context.brightness == Brightness.light;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final body = highContrast
        ? Color.alphaBlend(c.card, c.bg)
        : (tint ?? Color.alphaBlend(c.card, c.bg).withValues(alpha: light ? 0.62 : 0.5));
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: BackdropFilter(
        filter: ImageFilter.compose(
          outer: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          inner: const ColorFilter.matrix(_saturate),
        ),
        child: CustomPaint(
          foregroundPainter: highContrast ? null : _RimPainter(shape: shape, light: light),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: shape,
              color: highContrast ? body : null,
              // Inner sheen: light pooling at the top edge.
              gradient: highContrast
                  ? null
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.alphaBlend(Colors.white.withValues(alpha: light ? 0.35 : 0.08), body),
                        body,
                        body,
                      ],
                      stops: const [0, 0.45, 1],
                    ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Specular rim: bright at the top-left, fading, a faint catch-light at the
/// bottom-right, like light through a lens edge.
class _RimPainter extends CustomPainter {
  _RimPainter({required this.shape, required this.light});
  final OutlinedBorder shape;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = shape.getInnerPath(rect.deflate(0.5));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: light ? 0.95 : 0.32),
          Colors.white.withValues(alpha: light ? 0.25 : 0.06),
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: light ? 0.55 : 0.16),
        ],
        stops: const [0, 0.35, 0.65, 1],
      ).createShader(rect);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.light != light || old.shape != shape;
}
