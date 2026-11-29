import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// A soft gold light that rises from the bottom edge of the screen and
/// follows the voice, like Siri's edge light. The screen under it stays
/// visible and usable (it ignores touches). Nothing is drawn at level 0
/// unless [listening], so there is a quiet floor while waiting.
class VoiceLight extends StatelessWidget {
  const VoiceLight({super.key, required this.level, required this.visible});

  /// Voice loudness, 0 to 1.
  final double level;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final gold = context.colors.amber;
    // Gold on a pale screen reads far stronger than on black.
    final soft = context.brightness == Brightness.light ? 0.55 : 1.0;
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: visible ? level : 0),
        duration: const Duration(milliseconds: 120),
        builder: (_, v, _) => AnimatedOpacity(
          duration: const Duration(milliseconds: 260),
          opacity: visible ? 1 : 0,
          child: CustomPaint(painter: _LightPainter(gold: gold, level: v, soft: soft), size: Size.infinite),
        ),
      ),
    );
  }
}

class _LightPainter extends CustomPainter {
  _LightPainter({required this.gold, required this.level, required this.soft});
  final Color gold;
  final double level;
  final double soft;

  @override
  void paint(Canvas canvas, Size size) {
    // 72dp of light at rest, up to 200dp at full voice.
    final h = 72 + level * 128;
    final rect = Rect.fromLTWH(0, size.height - h, size.width, h);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [gold.withValues(alpha: (0.28 + level * 0.3) * soft), gold.withValues(alpha: 0)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.level != level || old.gold != gold || old.soft != soft;
}
