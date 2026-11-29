import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/prefs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import 'munshi_controller.dart';
import 'munshi_orb.dart';
import 'munshi_popover.dart';
import 'voice_light.dart';

/// Munshi over the tabs: the orb you can drag to either edge, the popover
/// that grows out of it, and the voice light. Lives in the app shell so it
/// floats over every tab and stays put when the tab changes.
class MunshiOverlay extends ConsumerStatefulWidget {
  const MunshiOverlay({super.key, this.bottomClearance = AppSpace.tabBarClearance});

  /// Room kept under the orb: the floating tab bar's, or less where the tabs are in a side rail.
  final double bottomClearance;

  @override
  ConsumerState<MunshiOverlay> createState() => _MunshiOverlayState();
}

class _MunshiOverlayState extends ConsumerState<MunshiOverlay> with TickerProviderStateMixin {
  static const _edge = AppSpace.s;
  static const _decel = 0.998;

  late final AnimationController _xCtl = AnimationController.unbounded(vsync: this)..addListener(_tick);
  late final AnimationController _yCtl = AnimationController.unbounded(vsync: this)..addListener(_tick);

  /// Where the orb is while it is being dragged or settling; null at rest on
  /// its saved spot.
  Offset? _pos;
  bool _dragging = false;
  Offset _grab = Offset.zero;
  Size _area = Size.zero;
  Rect _free = Rect.zero;
  bool _overDismiss = false;

  /// A settling orb was caught by a finger; it stays where it was grabbed.
  bool _caught = false;

  /// Idle for a few seconds: the orb slips half behind the screen edge so it stops covering the amounts down the
  /// right of every list. Any touch brings it back.
  static const _tuckAfter = Duration(seconds: 5);
  bool _tucked = false;
  Timer? _tuckTimer;

  void _untuck() {
    _tuckTimer?.cancel();
    if (_tucked) setState(() => _tucked = false);
    _tuckTimer = Timer(_tuckAfter, () {
      if (!mounted || _dragging || ref.read(munshiProvider).open) {
        _untuck();
        return;
      }
      setState(() => _tucked = true);
    });
  }

  @override
  void initState() {
    super.initState();
    _tuckTimer = Timer(_tuckAfter, () {
      if (mounted && !ref.read(munshiProvider).open) setState(() => _tucked = true);
    });
  }

  void _tick() {
    if (!_dragging) setState(() => _pos = Offset(_xCtl.value, _yCtl.value));
  }

  @override
  void dispose() {
    _tuckTimer?.cancel();
    _xCtl.dispose();
    _yCtl.dispose();
    super.dispose();
  }

  Offset _rest(OrbSpot s) => Offset(
    s.right ? _free.right : _free.left,
    _free.top + s.y * (_free.bottom - _free.top),
  );

  Offset get _dismissCentre => Offset(_area.width / 2, _area.height - widget.bottomClearance - AppSpace.xl);

  void _down() {
    _untuck();
    // Grabbing a settling orb stops it where it is: interruptible.
    if (_xCtl.isAnimating || _yCtl.isAnimating) {
      _caught = true;
      _pos = Offset(_xCtl.value, _yCtl.value);
      _xCtl.stop();
      _yCtl.stop();
    }
  }

  /// Finger lifted without dragging: carry on to the saved spot.
  void _up() {
    if (!_caught || _dragging) return;
    _caught = false;
    final p = _pos;
    if (p == null) return;
    _springTo(p, _rest(ref.read(orbSpotProvider)), Offset.zero, flicked: false);
  }

  void _panStart(DragStartDetails d) {
    _caught = false;
    _pos ??= _rest(ref.read(orbSpotProvider));
    _grab = d.globalPosition - _pos!;
    setState(() => _dragging = true);
  }

  void _panUpdate(DragUpdateDetails d) {
    final raw = d.globalPosition - _grab;
    // Resist past the free area instead of stopping dead.
    double soft(double v, double lo, double hi, double span) {
      if (v < lo) return lo - _rubber(lo - v, span);
      if (v > hi) return hi + _rubber(v - hi, span);
      return v;
    }

    final next = Offset(
      soft(raw.dx, _free.left, _free.right, _area.width),
      soft(raw.dy, _free.top, _free.bottom, _area.height),
    );
    final centre = next + const Offset(AppSizes.orb / 2, AppSizes.orb / 2);
    final over = (centre - _dismissCentre).distance < 48;
    if (over != _overDismiss) Haptics.select();
    setState(() {
      _pos = next;
      _overDismiss = over;
    });
  }

  double _rubber(double over, double span, [double k = 0.55]) => (over * span * k) / (span + k * over.abs());

  void _panEnd(DragEndDetails d) {
    final p = _pos!;
    setState(() => _dragging = false);
    if (_overDismiss) {
      _overDismiss = false;
      ref.read(munshiProvider.notifier).close();
      ref.read(munshiEnabledProvider.notifier).set(false);
      _pos = null;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Munshi hidden. Turn it back on in Settings.')));
      return;
    }
    // Where the flick is heading, like a scroll that keeps going.
    final v = d.velocity.pixelsPerSecond;
    double project(double v) => (v / 1000) * _decel / (1 - _decel);
    final aim = p + Offset(project(v.dx), project(v.dy)) * 0.2;
    final right = aim.dx + AppSizes.orb / 2 > _area.width / 2;
    final tx = right ? _free.right : _free.left;
    final ty = aim.dy.clamp(_free.top, _free.bottom);
    final span = math.max(1.0, _free.bottom - _free.top);
    ref.read(orbSpotProvider.notifier).set(OrbSpot(right: right, y: ((ty - _free.top) / span).clamp(0.0, 1.0)));
    if (Motion.reduced(context)) {
      setState(() => _pos = null);
      return;
    }
    _springTo(p, Offset(tx, ty), v, flicked: v.distance > 900);
  }

  void _springTo(Offset from, Offset to, Offset v, {required bool flicked}) {
    // Overshoot only when a flick carried it there.
    final spring = SpringDescription.withDampingRatio(mass: 1, stiffness: 380, ratio: flicked ? 0.8 : 1);
    _xCtl.value = from.dx;
    _yCtl.value = from.dy;
    _xCtl.animateWith(SpringSimulation(spring, from.dx, to.dx, v.dx)).whenCompleteOrCancel(_settled);
    _yCtl.animateWith(SpringSimulation(spring, from.dy, to.dy, v.dy));
  }

  void _settled() {
    if (!mounted || _dragging || _caught || _xCtl.isAnimating || _yCtl.isAnimating) return;
    setState(() => _pos = null);
  }

  @override
  Widget build(BuildContext context) {
    // A card put away: the orb gets its idle clock back.
    ref.listen(munshiProvider.select((m) => m.open), (was, open) {
      if (was == true && !open) _untuck();
    });
    final enabled = ref.watch(munshiEnabledProvider);
    final s = ref.watch(munshiProvider);
    final spot = ref.watch(orbSpotProvider);
    final mq = MediaQuery.of(context);

    return LayoutBuilder(
      builder: (context, box) {
        // The keyboard shrinks the body; where the orb lives must not move
        // with it, so place against the whole screen and only keep the orb
        // in view.
        final fullH = math.max(box.maxHeight, mq.size.height - mq.padding.top - mq.padding.bottom + mq.padding.top);
        _area = Size(box.maxWidth, fullH);
        _free = Rect.fromLTRB(
          _edge,
          mq.padding.top + AppSpace.s,
          math.max(_edge, box.maxWidth - AppSizes.orb - _edge),
          math.max(mq.padding.top + AppSpace.s, fullH - widget.bottomClearance - AppSizes.orb),
        );
        final home = _pos ?? _rest(spot);
        final orbCentre = home + const Offset(AppSizes.orb / 2, AppSizes.orb / 2);
        final fromBottom = orbCentre.dy > fullH / 2;
        final pos = Offset(home.dx, math.min(home.dy, math.max(_free.top, box.maxHeight - AppSizes.orb - AppSpace.s)));
        final onRight = orbCentre.dx > box.maxWidth / 2;
        final cardWidth = math.min(box.maxWidth - 2 * AppSpace.gutter, 360.0);

        return Stack(
          fit: StackFit.expand,
          children: [
            VoiceLight(level: s.level, visible: enabled && s.listening),
            if (enabled && s.open)
              // Tap anywhere else to put Munshi away.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: ref.read(munshiProvider.notifier).close,
                ),
              ),
            if (enabled && s.open)
              Positioned(
                left: onRight ? null : AppSpace.gutter,
                right: onRight ? AppSpace.gutter : null,
                top: fromBottom ? null : pos.dy + AppSizes.orb + AppSpace.m,
                bottom: fromBottom ? box.maxHeight - pos.dy + AppSpace.m : null,
                width: cardWidth,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(s.open),
                  tween: Tween(begin: Motion.reduced(context) ? 1 : 0.7, end: 1),
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  builder: (_, v, child) => Opacity(
                    opacity: ((v - 0.7) / 0.3).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: v,
                      // Grows out of the orb and goes back into it.
                      alignment: Alignment(onRight ? 1 : -1, fromBottom ? 1 : -1),
                      child: child,
                    ),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: math.max(160, box.maxHeight * 0.6)),
                    child: const SingleChildScrollView(child: MunshiPopover()),
                  ),
                ),
              ),
            if (enabled && _dragging)
              Positioned(
                left: _dismissCentre.dx - 28,
                top: _dismissCentre.dy - 28,
                child: AnimatedScale(
                  scale: _overDismiss ? 1.2 : 1,
                  duration: Motion.of(context, Motion.fast),
                  child: Semantics(
                    label: 'Drop here to hide Munshi',
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _overDismiss ? context.colors.expense : context.colors.card2,
                      ),
                      child: Icon(LucideIcons.x, color: _overDismiss ? AppFixed.white : context.colors.ink2),
                    ),
                  ),
                ),
              ),
            if (enabled)
              Positioned(
                left: pos.dx,
                top: pos.dy,
                child: Listener(
                  onPointerDown: (_) => _down(),
                  onPointerUp: (_) => _up(),
                  child: GestureDetector(
                    onTap: () {
                      Haptics.select();
                      final c = ref.read(munshiProvider.notifier);
                      // One button, one meaning for the moment it is in: start, stop talking, or ask again.
                      switch (ref.read(munshiProvider).phase) {
                        case MunshiPhase.closed:
                          c.open();
                        case MunshiPhase.listening:
                          c.finish();
                        case MunshiPhase.answered || MunshiPhase.noMatch || MunshiPhase.failed:
                          c.listen();
                        case MunshiPhase.rationale || MunshiPhase.preparing:
                          c.close();
                      }
                    },
                    // Hold to talk: speak while held, let go to ask.
                    onLongPressStart: (_) => ref.read(munshiProvider.notifier).open(),
                    onLongPressEnd: (_) {
                      if (ref.read(munshiProvider).listening) ref.read(munshiProvider.notifier).finish();
                    },
                    onPanStart: _panStart,
                    onPanUpdate: _panUpdate,
                    onPanEnd: _panEnd,
                    child: TweenAnimationBuilder<double>(
                      duration: Motion.of(context, Motion.slow),
                      curve: Motion.settle,
                      // Half behind the edge it sits on; never while a card is open or being dragged.
                      tween: Tween(
                        end: _tucked && !s.open && !_dragging && !Motion.reduced(context) ? (onRight ? 0.42 : -0.42) : 0,
                      ),
                      builder: (_, x, child) => FractionalTranslation(translation: Offset(x, 0), child: child),
                      child: Pressable(
                        scale: 0.92,
                        child: AnimatedScale(
                          scale: _dragging ? 1.12 : 1,
                          duration: Motion.of(context, Motion.fast),
                          child: MunshiOrb(listening: s.listening, level: s.level),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
