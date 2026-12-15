import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/money.dart';

/// Motion tokens: the one set of durations and curves for the whole app
/// (`docs/guidelines/design.md` section 11). Everything that opens, closes or
/// changes in place takes its timing from here, and every duration goes
/// through [of] so the system "remove animations" setting (and only that)
/// turns it into an instant change.
abstract final class Motion {
  /// Press feedback, fades, small in-place changes, a menu or dialog leaving.
  static const fast = Duration(milliseconds: 150);

  /// Standard in-place change, a menu or dialog arriving.
  static const base = Duration(milliseconds: 300);
  static const slow = Duration(milliseconds: 520);

  /// A sheet sliding up (Material 3 emphasized, a little over base so the travel reads).
  static const open = Duration(milliseconds: 350);

  /// A sheet sliding away: leaving is quicker than arriving.
  static const close = Duration(milliseconds: 220);

  /// Material 3 emphasized decelerate: for things entering (sheet up, dialog in, menu out of its button).
  static const enter = Cubic(0.05, 0.7, 0.1, 1);

  /// Material 3 emphasized accelerate: for things leaving.
  static const exit = Cubic(0.3, 0, 0.8, 0.15);

  /// Settle with a hint of overshoot. Only for motion that follows a
  /// gesture carrying momentum (a swipe release), never for a plain tap.
  static const spring = Cubic(0.34, 1.36, 0.64, 1);

  /// Critically damped settle, no overshoot: the default for tap-driven
  /// changes in place (press release, selection thumbs, toggles).
  static const settle = Cubic(0.22, 1, 0.36, 1);
  static const out = Curves.easeOutCubic;

  /// True when the system asks for no animation ("Remove animations", i.e. the transition animation scale is 0).
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  static Duration of(BuildContext context, Duration d) => reduced(context) ? Duration.zero : d;
}

/// Shrinks its child slightly while a finger is down, springs back on
/// release. Listens to raw pointers, so the child's own tap handling
/// (InkWell, buttons) is untouched.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.scale = 0.96, this.enabled = true});
  final Widget child;
  final double scale;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.enabled && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Motion.of(context, _down ? Motion.fast : Motion.base),
        curve: _down ? Curves.easeOut : Motion.settle,
        child: widget.child,
      ),
    );
  }
}

/// Fades and lifts its child in once, when first mounted. [index] staggers
/// siblings (capped so long lists don't wait).
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  // The stagger lives inside the controller (an Interval), not a timer, so
  // it is interruptible and never outlives the widget.
  // Short on purpose: content has to be readable at once, the motion only
  // softens its arrival (the whole stagger finishes within half a second).
  static const _duration = Duration(milliseconds: 320);
  late final Duration _delay = Duration(milliseconds: 30 * math.min(widget.index, 6));
  late final AnimationController _c = AnimationController(vsync: this, duration: _duration + _delay);
  late final Animation<double> _a = CurvedAnimation(
    parent: _c,
    curve: Interval(_delay.inMilliseconds / (_duration + _delay).inMilliseconds, 1, curve: Motion.out),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _a,
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, child) => Transform.translate(offset: Offset(0, 8 * (1 - _a.value)), child: child),
        child: widget.child,
      ),
    );
  }
}

/// A money figure that counts to its new value (ease-out, no overshoot).
/// Semantics always carry the final value.
class AnimatedMoney extends StatefulWidget {
  const AnimatedMoney({super.key, required this.paise, required this.style, this.format = formatPaise});
  final int paise;
  final TextStyle style;
  final String Function(int) format;

  @override
  State<AnimatedMoney> createState() => _AnimatedMoneyState();
}

class _AnimatedMoneyState extends State<AnimatedMoney> {
  // Counts up from zero on first show, then from the previous value.
  late int _from = (widget.paise * 0.82).round();

  @override
  void didUpdateWidget(AnimatedMoney old) {
    super.didUpdateWidget(old);
    if (old.paise != widget.paise) _from = old.paise;
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(widget.paise),
      tween: Tween(begin: _from.toDouble(), end: widget.paise.toDouble()),
      duration: Motion.of(context, const Duration(milliseconds: 900)),
      curve: Curves.easeOutExpo,
      builder: (_, v, _) => Text(widget.format(v.round()), style: widget.style),
    );
  }
}

/// Swap with a blur + fade (hide/show balance).
class BlurSwitcher extends StatelessWidget {
  const BlurSwitcher({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.base),
      switchInCurve: Motion.out,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.center, children: [...previous, ?current]),
      transitionBuilder: (child, a) => AnimatedBuilder(
        animation: a,
        builder: (_, c) {
          final sigma = (1 - a.value) * 10;
          return Opacity(
            opacity: a.value,
            child: sigma < 0.05
                ? c
                : ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: c,
                  ),
          );
        },
        child: child,
      ),
      child: child,
    );
  }
}

/// Continuous rotation while [active] (sync in progress).
class Spinning extends StatefulWidget {
  const Spinning({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<Spinning> createState() => _SpinningState();
}

class _SpinningState extends State<Spinning> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Spinning old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active && !Motion.reduced(context)) {
      if (!_c.isAnimating) _c.repeat();
    } else if (_c.isAnimating) {
      // Finish the current turn instead of snapping.
      _c.forward().whenComplete(_c.reset);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(turns: _c, child: widget.child);
}

/// Scale "pop" whenever [value] changes (badges, counts).
class Pop extends StatelessWidget {
  const Pop({super.key, required this.value, required this.child});
  final Object value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(value),
      tween: Tween(begin: Motion.reduced(context) ? 1 : 1.12, end: 1),
      duration: Motion.of(context, Motion.base),
      curve: Motion.settle,
      builder: (_, s, c) => Transform.scale(scale: s, child: c),
      child: child,
    );
  }
}

/// Horizontal shake, triggered by bumping [trigger] (rejected input).
class Shake extends StatefulWidget {
  const Shake({super.key, required this.trigger, required this.child});
  final int trigger;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger && !Motion.reduced(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) =>
        Transform.translate(offset: Offset(math.sin(_c.value * math.pi * 6) * 8 * (1 - _c.value), 0), child: child),
    child: widget.child,
  );
}
