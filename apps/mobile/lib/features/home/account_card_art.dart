import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Which real-world object an account type is drawn as.
enum CardFace { credit, debit, savings, cash, wallet, investment, plain }

CardFace cardFaceOf(String type) => switch (type) {
  'credit_card' || 'credit' => CardFace.credit,
  'bank' => CardFace.debit,
  'savings' => CardFace.savings,
  'cash' => CardFace.cash,
  'wallet' => CardFace.wallet,
  'investment' => CardFace.investment,
  _ => CardFace.plain,
};

extension CardFaceX on CardFace {
  /// Plastic cards carry a chip and a contactless mark.
  bool get isPlastic => this == CardFace.credit || this == CardFace.debit || this == CardFace.savings;
}

/// The EMV chip: a gold rounded plate with the contact grooves.
class CardChip extends StatelessWidget {
  const CardChip({super.key});

  @override
  Widget build(BuildContext context) =>
      const SizedBox(width: 30, height: 22, child: CustomPaint(painter: _ChipPainter()));
}

class _ChipPainter extends CustomPainter {
  const _ChipPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5));
    canvas.drawRRect(
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [CardArt.chipLight, CardArt.chipDeep],
        ).createShader(Offset.zero & size),
    );
    final line = Paint()
      ..color = CardArt.chipLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final w = size.width, h = size.height;
    canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), line);
    canvas.drawLine(Offset(w * 0.34, 0), Offset(w * 0.34, h), line);
    canvas.drawLine(Offset(w * 0.66, 0), Offset(w * 0.66, h), line);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.34, h * 0.28, w * 0.32, h * 0.44), const Radius.circular(2)),
      line,
    );
    canvas.drawRRect(r.deflate(0.4), line);
  }

  @override
  bool shouldRepaint(_ChipPainter old) => false;
}

/// The contactless mark: three arcs opening to the right.
class ContactlessMark extends StatelessWidget {
  const ContactlessMark({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 16, height: 20, child: CustomPaint(painter: _ContactlessPainter(color)));
}

class _ContactlessPainter extends CustomPainter {
  const _ContactlessPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final c = Offset(-size.width * 0.35, size.height / 2);
    for (var i = 1; i <= 3; i++) {
      final r = size.width * 0.42 * i;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r + size.width * 0.35), -0.62, 1.24, false, paint);
    }
  }

  @override
  bool shouldRepaint(_ContactlessPainter old) => old.color != color;
}

/// Card network mark, drawn so no brand asset is bundled. Unknown networks
/// draw nothing.
class NetworkMark extends StatelessWidget {
  const NetworkMark({super.key, required this.network});
  final String? network;

  @override
  Widget build(BuildContext context) {
    const ink = AppFixed.white;
    // A drawn network wordmark (a picture, not text): it keeps its own size, at most w600 and no custom tracking.
    TextStyle word(double size, {FontStyle style = FontStyle.normal}) => TextStyle(
      color: ink,
      fontSize: size,
      fontWeight: FontWeight.w600,
      fontStyle: style,
      height: 1,
    );
    return switch (network) {
      'mastercard' => const SizedBox(width: 30, height: 18, child: CustomPaint(painter: _DiscsPainter())),
      'visa' => Text('VISA', style: word(15, style: FontStyle.italic)),
      'rupay' => Text('RuPay', style: word(13, style: FontStyle.italic)),
      'amex' => Text('AMEX', style: word(12)),
      'diners' => Text('Diners', style: word(12)),
      'discover' => Text('DISCOVER', style: word(9)),
      _ => const SizedBox.shrink(),
    };
  }
}

class _DiscsPainter extends CustomPainter {
  const _DiscsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    canvas.drawCircle(Offset(r, r), r, Paint()..color = CardArt.discRed);
    canvas.drawCircle(Offset(size.width - r, r), r, Paint()..color = CardArt.discAmber.withValues(alpha: 0.92));
  }

  @override
  bool shouldRepaint(_DiscsPainter old) => false;
}

/// Background drawing behind the text: a sheen for plastic, guilloche lines
/// for a banknote, a stitched edge for a wallet, a sparkline for investments.
class CardBackdrop extends CustomPainter {
  const CardBackdrop(this.face, {required this.radius});
  final CardFace face;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = AppFixed.white;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ink.withValues(alpha: 0.12);
    switch (face) {
      case CardFace.credit || CardFace.debit || CardFace.savings:
        // Soft diagonal sheen and two faint rings, like moulded plastic.
        canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [ink.withValues(alpha: 0.16), ink.withValues(alpha: 0), ink.withValues(alpha: 0.05)],
              stops: const [0, 0.55, 1],
            ).createShader(Offset.zero & size),
        );
        final c = Offset(size.width * 0.92, size.height * 0.1);
        canvas.drawCircle(c, size.height * 0.55, stroke);
        canvas.drawCircle(c, size.height * 0.85, stroke..color = ink.withValues(alpha: 0.07));
      case CardFace.cash:
        // Guilloche: interleaved sine waves, the pattern on notes.
        for (var k = 0; k < 9; k++) {
          final path = Path();
          for (var x = 0.0; x <= size.width; x += 3) {
            final y = size.height * (0.15 + k * 0.09) + math.sin(x / 14 + k * 0.7) * 7;
            x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
          }
          canvas.drawPath(path, stroke..color = ink.withValues(alpha: k.isEven ? 0.14 : 0.08));
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius((Offset.zero & size).deflate(7), Radius.circular(radius - 6)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = ink.withValues(alpha: 0.22),
        );
      case CardFace.wallet:
        final inset = (Offset.zero & size).deflate(7);
        final edge = RRect.fromRectAndRadius(inset, Radius.circular(radius - 6));
        final dash = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = ink.withValues(alpha: 0.35);
        for (final m in (Path()..addRRect(edge)).computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 7) {
            canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), dash);
          }
        }
        // Clasp notch on the right edge.
        canvas.drawCircle(Offset(size.width, size.height * 0.5), 9, Paint()..color = ink.withValues(alpha: 0.14));
      case CardFace.investment:
        final path = Path()..moveTo(0, size.height * 0.78);
        const pts = [0.66, 0.72, 0.55, 0.6, 0.4, 0.46, 0.28];
        for (var i = 0; i < pts.length; i++) {
          path.lineTo(size.width * (i + 1) / pts.length, size.height * pts[i]);
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeJoin = StrokeJoin.round
            ..color = ink.withValues(alpha: 0.2),
        );
        final fill = Path.from(path)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(
          fill,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [ink.withValues(alpha: 0.14), ink.withValues(alpha: 0)],
            ).createShader(Offset.zero & size),
        );
      case CardFace.plain:
        canvas.drawCircle(Offset(size.width * 0.9, size.height * 0.1), size.height * 0.6, stroke);
    }
  }

  @override
  bool shouldRepaint(CardBackdrop old) => old.face != face || old.radius != radius;
}
