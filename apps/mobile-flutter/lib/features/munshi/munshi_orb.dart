import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/motion.dart';
import '../../theme/tokens.dart';

/// Munshi's button: a small bead of dark ink with a lit rim and a gold light
/// inside. It breathes slowly while idle and glows with the voice while
/// listening. Drawing only; the overlay handles touch and position.
class MunshiOrb extends StatefulWidget {
  const MunshiOrb({super.key, required this.listening, required this.level});
  final bool listening;

  /// Voice loudness, 0 to 1.
  final double level;

  @override
  State<MunshiOrb> createState() => _MunshiOrbState();
}

class _MunshiOrbState extends State<MunshiOrb> with SingleTickerProviderStateMixin {
  bool _started = false;
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _breath.stop();
    } else if (!_started) {
      // Two slow breaths when it arrives, then rest: an orb that pulses for
      // ever is noise, and it keeps the screen from ever going idle.
      _started = true;
      _breath.repeat(count: 2);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: widget.listening ? 'Munshi is listening' : 'Ask Munshi',
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: AppSizes.orb,
          child: AnimatedBuilder(
            animation: _breath,
            builder: (_, _) => CustomPaint(
              painter: _OrbPainter(
                gold: c.amber,
                breath: math.sin(_breath.value * 2 * math.pi) * 0.5 + 0.5,
                level: widget.listening ? widget.level : 0,
                listening: widget.listening,
              ),
              child: Center(
                child: CustomPaint(
                  size: const Size(22, 20),
                  painter: _MarkPainter(
                    color: widget.listening ? c.amber : AppFixed.white,
                    level: widget.listening ? widget.level : 0,
                    breath: math.sin(_breath.value * 2 * math.pi) * 0.5 + 0.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Munshi's mark: three rounded bars like a voice, not a stock microphone. They sway a little at rest and follow
/// the voice level while listening.
class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.color, required this.level, required this.breath});
  final Color color;
  final double level;
  final double breath;

  @override
  void paint(Canvas canvas, Size size) {
    const base = [0.42, 0.9, 0.58];
    const sway = [0.0, 0.5, 1.0];
    final w = size.width / 5;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w;
    for (var i = 0; i < 3; i++) {
      final wobble = (math.sin((breath + sway[i]) * math.pi) * 0.08).abs();
      final h = ((base[i] + wobble) * (0.7 + level * 0.6)).clamp(0.2, 1.0) * size.height;
      final x = w * 0.5 + w * 2 * i;
      canvas.drawLine(Offset(x, (size.height - h) / 2 + w / 2), Offset(x, (size.height + h) / 2 - w / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color || old.level != level || old.breath != breath;
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({required this.gold, required this.breath, required this.level, required this.listening});
  final Color gold;
  final double breath;
  final double level;
  final bool listening;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final centre = size.center(Offset.zero);
    // Shadow so the bead lifts off any screen.
    canvas.drawCircle(
      centre.translate(0, 3),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(centre, r, Paint()..color = AppFixed.orbInk);
    // Light inside: lower right, so it reads as a lamp not a badge.
    final glow = listening ? 0.35 + level * 0.55 : 0.18 + breath * 0.14;
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.35, 0.45),
          radius: listening ? 0.9 + level * 0.3 : 0.8,
          colors: [gold.withValues(alpha: glow), gold.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    // Lit rim, brightest top left like the Slab rim, gold when listening.
    canvas.drawCircle(
      centre,
      r - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = listening ? 1.5 : 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (listening ? gold : Colors.white).withValues(alpha: listening ? 0.9 : 0.35),
            gold.withValues(alpha: listening ? 0.5 : 0.25),
            Colors.white.withValues(alpha: 0.05),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.breath != breath || old.level != level || old.listening != listening || old.gold != gold;
}
