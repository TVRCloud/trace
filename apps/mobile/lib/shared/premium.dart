import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import 'haptics.dart';
import 'large_title_scaffold.dart';
import 'motion.dart';
import 'widgets/pills.dart';
import 'widgets/rows.dart';

/// The raised surface of the money screens. A card with a lit top edge (a
/// one-pixel rim that catches light at the top-left), an optional soft glow
/// of [tint] bleeding in from the corner, and a press that answers on
/// touch-down. Use it instead of a stock `Card` for anything that carries a
/// figure. Never stack one on another.
class Slab extends StatelessWidget {
  const Slab({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpace.gutter),
    this.tint,
    this.radius = AppRadii.lg,
    this.semanticLabel,
    this.haptic = true,
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// Colour of the glow in the top-right corner. Null for a plain slab.
  final Color? tint;
  final double radius;

  /// Spoken description when the slab is tappable; the children are hidden
  /// from the screen reader so it is read once.
  final String? semanticLabel;
  final bool haptic;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final light = context.brightness == Brightness.light;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    Widget body = CustomPaint(
      foregroundPainter: _Rim(radius: radius, light: light),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          color: light ? c.card : null,
          gradient: light
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color.alphaBlend(Colors.white.withValues(alpha: 0.05), c.card), c.card],
                ),
          shadows: AppShadows.sm(context.brightness),
        ),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape),
          child: Stack(
            children: [
              if (tint != null)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(1.0, -1.1),
                        radius: 1.1,
                        colors: [
                          tint!.withValues(alpha: light ? 0.16 : 0.26),
                          tint!.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
    if (onTap == null) return body;
    body = Pressable(
      scale: 0.975,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (haptic) Haptics.select();
          onTap!();
        },
        child: body,
      ),
    );
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      onTap: onTap,
      child: body,
    );
  }
}

class _Rim extends CustomPainter {
  _Rim({required this.radius, required this.light});
  final double radius;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(radius));
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            light ? Colors.black.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.2),
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: light ? 0 : 0.05),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.light != light || old.radius != radius;
}

/// A ring that sweeps to [value] (0 to 1) with a soft glow, the number or
/// icon in the middle given as [child]. It starts from the previous value
/// when [value] changes, so it never jumps. Collapses under "remove
/// animations".
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.color,
    this.size = 56,
    this.stroke = 6,
    this.child,
    this.semanticLabel,
  });
  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: v),
          duration: Motion.of(context, const Duration(milliseconds: 900)),
          curve: Motion.settle,
          builder: (_, a, child) => CustomPaint(
            painter: _RingPainter(value: a, color: color, track: c.ink.withValues(alpha: 0.09), stroke: stroke),
            child: Center(child: child),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color, required this.track, required this.stroke});
  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset(stroke / 2, stroke / 2) & Size(size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, base..color = track);
    if (value <= 0.001) return;
    final sweep = math.pi * 2 * value;
    final shader = SweepGradient(
      startAngle: 0,
      endAngle: math.max(sweep, 0.2),
      colors: [color.withValues(alpha: 0.55), color],
      transform: const GradientRotation(-math.pi / 2),
    ).createShader(rect);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke
        ..color = color.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.9),
    );
    // The paint's own alpha multiplies the shader, so the track's faint colour must go.
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      base
        ..color = Colors.black
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track || old.stroke != stroke;
}

/// A bar that grows to [value] (0 to 1) with a glow under the fill and
/// optional tick [marks] (an alert level). Rounded at both ends.
class GlowBar extends StatelessWidget {
  const GlowBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
    this.marks = const [],
    this.semanticLabel,
  });
  final double value;
  final Color color;
  final double height;

  /// Positions (0 to 1) of thin ticks over the bar.
  final List<double> marks;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: SizedBox(
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: v),
          duration: Motion.of(context, const Duration(milliseconds: 800)),
          curve: Motion.settle,
          builder: (_, a, _) => LayoutBuilder(
            builder: (_, box) {
              final w = box.maxWidth;
              final fill = math.max(a * w, a > 0 ? height : 0.0);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.ink.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(height),
                      ),
                    ),
                  ),
                  if (a > 0)
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: fill,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(height),
                          gradient: LinearGradient(colors: [color.withValues(alpha: 0.7), color]),
                          boxShadow: [
                            BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 10, offset: const Offset(0, 2)),
                          ],
                        ),
                      ),
                    ),
                  for (final m in marks)
                    Positioned(
                      left: (m.clamp(0.0, 1.0) * w) - 0.5,
                      top: -2,
                      bottom: -2,
                      width: 1.5,
                      child: ColoredBox(color: c.ink.withValues(alpha: 0.28)),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Page for a screen pushed from a tab: the same large title and blurred
/// bar as the tab roots, with a round back button. Use it instead of
/// `Scaffold` + `AppBar` so every screen shares one header.
class DetailScaffold extends StatelessWidget {
  const DetailScaffold({
    super.key,
    required this.title,
    this.children,
    this.slivers,
    this.actions = const [],
    this.onRefresh,
    this.bottomBar,
  });
  final String title;
  final List<Widget>? children;
  final List<Widget>? slivers;
  final List<Widget> actions;
  final Future<void> Function()? onRefresh;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    return LargeTitleScaffold(
      title: title,
      slivers: slivers,
      actions: actions,
      onRefresh: onRefresh,
      bottomBar: bottomBar,
      leading: RoundIconButton(
        tooltip: 'Back',
        icon: LucideIcons.chevronLeft,
        onPressed: () {
          if (context.canPop()) context.pop();
        },
      ),
      children: children,
    );
  }
}

/// Stagger a list: wrap the n-th item so it arrives a beat after the last.
/// Same motion as [Entrance], with the index capped so long lists do not
/// wait.
Widget staggered(int index, Widget child) => Entrance(index: index, child: child);

/// A short burst of confetti from the middle of its box when [trigger]
/// changes (a goal reached). One-shot, decorative, skipped under "remove
/// animations". Ignores touches.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key, required this.trigger, required this.child});
  final int trigger;
  final Widget child;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  static const _colors = [
    RowColors.yellow,
    RowColors.pink,
    RowColors.blue,
    RowColors.green,
    RowColors.purple,
    RowColors.amber,
  ];
  late final List<_Bit> _bits = _makeBits();

  List<_Bit> _makeBits() {
    final r = math.Random(7);
    return [
      for (var i = 0; i < 36; i++)
        _Bit(
          angle: -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.3,
          speed: 140 + r.nextDouble() * 220,
          spin: (r.nextDouble() - 0.5) * 12,
          size: 4 + r.nextDouble() * 5,
          color: _colors[i % _colors.length],
        ),
    ];
  }

  @override
  void didUpdateWidget(ConfettiBurst old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger && !Motion.reduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, _) =>
                    _c.isDismissed ? const SizedBox.shrink() : CustomPaint(painter: _ConfettiPainter(_bits, _c.value)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Bit {
  const _Bit({required this.angle, required this.speed, required this.spin, required this.size, required this.color});
  final double angle;
  final double speed;
  final double spin;
  final double size;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.bits, this.t);
  final List<_Bit> bits;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = size.center(Offset.zero);
    final eased = Curves.easeOutCubic.transform(t);
    for (final b in bits) {
      final dx = math.cos(b.angle) * b.speed * eased;
      // Gravity pulls it down after the throw.
      final dy = math.sin(b.angle) * b.speed * eased + 260 * t * t;
      canvas.save();
      canvas.translate(origin.dx + dx, origin.dy + dy);
      canvas.rotate(b.spin * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: b.size, height: b.size * 1.6),
          const Radius.circular(1.5),
        ),
        Paint()..color = b.color.withValues(alpha: (1 - t * t).clamp(0.0, 1.0)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// A figure in the big display style that counts to its value and blurs
/// into place when the balance is hidden. Thin wrapper so every hero reads
/// the same.
class HeroFigure extends StatelessWidget {
  const HeroFigure({super.key, required this.text, required this.style, this.paise, this.format});

  /// What to show when it cannot count (hidden balance, text).
  final String text;
  final TextStyle style;

  /// When given, counts to this value and formats it with [format].
  final int? paise;
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: BlurSwitcher(
        child: paise != null && format != null
            ? AnimatedMoney(key: const ValueKey('count'), paise: paise!, style: style, format: format!)
            : Text(text, key: ValueKey(text), style: style),
      ),
    );
  }
}

/// Soft frosted blob behind a hero for depth: two slow-moving colour
/// fields. Decorative; stays still under "remove animations".
class AuroraBackdrop extends StatefulWidget {
  const AuroraBackdrop({super.key, required this.colors, this.child});
  final List<Color> colors;
  final Widget? child;

  @override
  State<AuroraBackdrop> createState() => _AuroraBackdropState();
}

class _AuroraBackdropState extends State<AuroraBackdrop> with SingleTickerProviderStateMixin {
  // Slower than 0.2 Hz on purpose (a cycle takes 14 s): atmosphere, not motion.
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 14));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final light = context.brightness == Brightness.light;
    final a = widget.colors.first;
    final b = widget.colors.length > 1 ? widget.colors[1] : a;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return Stack(
          children: [
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 36, sigmaY: 36),
                child: CustomPaint(painter: _Aurora(a, b, t, light ? 0.5 : 0.7)),
              ),
            ),
            ?child,
          ],
        );
      },
      child: widget.child,
    );
  }
}

class _Aurora extends CustomPainter {
  _Aurora(this.a, this.b, this.t, this.strength);
  final Color a;
  final Color b;
  final double t;
  final double strength;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawCircle(
      Offset(s.width * (0.2 + 0.25 * t), s.height * 0.2),
      s.shortestSide * 0.55,
      Paint()..color = a.withValues(alpha: strength),
    );
    canvas.drawCircle(
      Offset(s.width * (0.85 - 0.25 * t), s.height * 0.9),
      s.shortestSide * 0.5,
      Paint()..color = b.withValues(alpha: strength),
    );
  }

  @override
  bool shouldRepaint(_Aurora old) => old.t != t || old.a != a || old.b != b;
}

/// The hero card: the one bold surface of a screen (the Overview and Accounts heroes, the Profile card). It follows the
/// theme. Light: a raised white card with a tiny tonal step toward the page, a hairline and a small neutral shadow.
/// Dark: one lifted step above `card` with a 1px top highlight and no shadow (dark separates by tone). No glow or
/// grain (a [HeroTint] adds a quiet two-stop wash): the figure, set large in Bricolage, and the day bars carry it. Whatever sits on it reads [AppColors] with
/// the hero ink ([AppColors.onHeroCard]). Never put a [Slab] or another hero card on it.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(AppSpace.l, AppSpace.l, AppSpace.l, AppSpace.gutter),
    this.onTap,
    this.semanticLabel,
    this.tint = HeroTint.neutral,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// The wash: Home's warm ember, Plan's sea green, or none (Accounts, Profile, the tour). A tint runs its two stops
  /// at 160deg, the first held for 40% of the way in light and 35% in dark; its accent text colour is the tint's own.
  final HeroTint tint;

  static LinearGradient _gradient(AppColors c, Brightness b, HeroTint tint) {
    final (start, end) = c.heroStops(tint);
    if (tint == HeroTint.neutral) {
      return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [start, end]);
    }
    // CSS 160deg: toward the bottom, a little to the right.
    return LinearGradient(
      begin: const Alignment(-0.34, -0.94),
      end: const Alignment(0.34, 0.94),
      colors: [start, start, end],
      stops: [0, b == Brightness.light ? 0.4 : 0.35, 1],
    );
  }

  /// Wraps a control that sits on a tappable page (a switch, the day bars): a touch that starts on it never presses
  /// the page in. Both tap recognisers report a touch-down before the arena decides, so without this the page sank
  /// while a finger rested on the bars.
  static Widget control({required Widget child}) => _Claim(child: child);

  /// The hero surface for a small drawn piece that is not a whole card (the tour's lock tile, the sign-in sheet's
  /// picture): the same two stops, hairline and shadow as the card.
  static ShapeDecoration decoration(BuildContext context, {required OutlinedBorder shape}) {
    final c = context.colors;
    return ShapeDecoration(
      shape: shape.copyWith(side: BorderSide(color: c.heroLine)),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [c.heroSurface, c.heroSurface2],
      ),
      shadows: AppShadows.hero(context.brightness),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.colors;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.xl));
    Widget body = DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: _gradient(c, context.brightness, tint),
        shadows: AppShadows.hero(context.brightness),
      ),
      child: CustomPaint(
        foregroundPainter: _HeroEdge(
          radius: AppRadii.xl,
          line: c.heroLine,
          topOnly: context.brightness == Brightness.dark,
        ),
        child: Theme(
          data: theme.copyWith(extensions: [c.onHeroTint(tint)]),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: c.heroInk),
            // The card's own animations (count-up, bars, press) repaint inside this boundary.
            child: RepaintBoundary(
              child: HeroSurfaceScope(child: Padding(padding: padding, child: child)),
            ),
          ),
        ),
      ),
    );
    if (onTap == null) return body;
    return Semantics(
      button: true,
      label: semanticLabel,
      onTap: onTap,
      child: _PagePress(onTap: onTap!, child: body),
    );
  }
}

/// The hero card's edge: a 1px hairline all round in light; in dark only a highlight along the top that fades out
/// down the sides, like light catching the lip of a raised surface.
class _HeroEdge extends CustomPainter {
  const _HeroEdge({required this.radius, required this.line, required this.topOnly});
  final double radius;
  final Color line;
  final bool topOnly;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (topOnly) {
      paint.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [line, line.withValues(alpha: 0)],
        stops: [0, (radius * 1.5 / size.height).clamp(0.05, 1.0)],
      ).createShader(rect);
    } else {
      paint.color = line;
    }
    canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(radius)), paint);
  }

  @override
  bool shouldRepaint(_HeroEdge old) => old.line != line || old.topOnly != topOnly || old.radius != radius;
}

/// The page's own press: it sinks only while the page itself holds the tap, so a switch or the bars on it (which win
/// the tap) never press the whole page with them.
class _PagePress extends StatefulWidget {
  const _PagePress({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PagePress> createState() => _PagePressState();
}

class _PagePressState extends State<_PagePress> {
  bool _down = false;

  /// A control on the page took this touch (see [HeroCard.control]).
  bool _claimed = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      // A control's claim lasts for its touch; the next touch starts clean.
      onPointerUp: (_) => _claimed = false,
      onPointerCancel: (_) => _claimed = false,
      child: _ClaimScope(state: this, child: _gesture(context)),
    );
  }

  Widget _gesture(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        if (!_claimed) _set(true);
      },
      onTapCancel: () => _set(false),
      onTapUp: (_) => _set(false),
      onTap: () {
        Haptics.select();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.98 : 1,
        duration: Motion.of(context, _down ? Motion.fast : Motion.base),
        curve: _down ? Curves.easeOut : Motion.settle,
        child: widget.child,
      ),
    );
  }
}

class _ClaimScope extends InheritedWidget {
  const _ClaimScope({required this.state, required super.child});
  final _PagePressState state;

  @override
  bool updateShouldNotify(_ClaimScope old) => old.state != state;
}

class _Claim extends StatelessWidget {
  const _Claim({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_ClaimScope>();
    if (scope == null) return child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        scope.state._claimed = true;
        scope.state._set(false);
      },
      child: child,
    );
  }
}
