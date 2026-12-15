import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// The dock's one piece of glass: a fully rounded capsule of [width] x [height] that blurs what scrolls under it
/// (the dock's is the only backdrop filter on the screen), a tinted translucent body from the theme's card colours
/// lighter at the top, a hairline border, a faint highlight just inside the top edge and a soft shadow. It is
/// repainted on its own (`RepaintBoundary`) and clipped to its shape so the blur never leaks. Under high contrast the
/// body is opaque. Content on it is the dock's icons only.
class GlassCapsule extends StatelessWidget {
  const GlassCapsule({super.key, required this.width, required this.height, required this.child});
  final double width;
  final double height;
  final Widget child;

  static const blur = 22.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final light = context.brightness == Brightness.light;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final radius = BorderRadius.circular(height / 2);
    final base = Color.alphaBlend(c.card, c.bg);
    final top = highContrast ? base : base.withValues(alpha: light ? 0.8 : 0.66);
    final bottom = highContrast ? base : base.withValues(alpha: light ? 0.62 : 0.5);
    return RepaintBoundary(
      child: CustomPaint(
        // Outside the glass only: a shadow painted under a translucent body would show through it.
        painter: _ShadowPainter(color: Colors.black.withValues(alpha: light ? 0.12 : 0.5)),
        child: SizedBox(
          width: width,
          height: height,
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: CustomPaint(
                foregroundPainter: highContrast ? null : _RimPainter(border: c.glassBorder, light: light),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom]),
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A soft drop shadow of the capsule that never paints inside it.
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(80)),
      Path()..addRRect(shape),
    );
    canvas
      ..save()
      ..clipPath(outside)
      ..drawRRect(shape.shift(const Offset(0, 10)), Paint()..color = color..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14))
      ..restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter old) => old.color != color;
}

/// The 1 px hairline and the inset highlight along the top edge.
class _RimPainter extends CustomPainter {
  const _RimPainter({required this.border, required this.light});
  final Color border;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).deflate(0.5), Radius.circular(r - 0.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = border,
    );
    final line = Rect.fromLTRB(r * 0.8, 1.5, size.width - r * 0.8, 2.5);
    if (line.width <= 0) return;
    final hi = Colors.white.withValues(alpha: light ? 0.9 : 0.22);
    canvas.drawRect(
      line,
      Paint()..shader = LinearGradient(colors: [hi.withValues(alpha: 0), hi, hi.withValues(alpha: 0)]).createShader(line),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.border != border || old.light != light;
}
