import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/goals_api.dart';
import '../../core/money.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../shared/motion.dart' show displayMoney;
import '../../theme/tokens.dart';

/// The one bold moment on the Goals screen: everything put aside so far, as
/// a big figure that counts to its value over a slow field of colour, with
/// one thin bar for how close all the goals are together.
class GoalHero extends StatelessWidget {
  const GoalHero({super.key, required this.goals, required this.hidden});
  final List<SavingsGoal> goals;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final saved = goals.fold<int>(0, (s, g) => s + g.savedAmount);
    final target = goals.fold<int>(0, (s, g) => s + g.targetAmount);
    final reached = goals.where((g) => g.reached).length;
    final togo = goals.fold<int>(0, (s, g) => s + g.left);
    final progress = target <= 0 ? 0.0 : (saved / target).clamp(0.0, 1.0);
    String money(int p) => hidden ? '••••' : formatPaise(p);
    final n = goals.length;
    final detail = reached == n
        ? 'All $n ${n == 1 ? 'goal' : 'goals'} done'
        : '${money(togo)} to go across ${n - reached} ${n - reached == 1 ? 'goal' : 'goals'}';
    return Semantics(
      container: true,
      label: 'Saved so far ${hidden ? 'hidden' : spokenPaise(saved)}, $detail',
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          child: DecoratedBox(
            decoration: BoxDecoration(color: c.card),
            child: _Field(
              a: c.hero,
              b: RowColors.purple,
              strength: context.brightness == Brightness.light ? 0.5 : 0.7,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.l,
                  AppSpace.l,
                  AppSpace.l,
                  AppSpace.l,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Saved so far',
                      style: t.bodyMedium?.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    HeroFigure(
                      text: money(saved),
                      paise: hidden ? null : saved,
                      format: formatPaise,
                      style: displayMoney(context, size: 44),
                    ),
                    const SizedBox(height: AppSpace.m),
                    GlowBar(value: progress, color: c.hero, height: 6),
                    const SizedBox(height: AppSpace.s),
                    Text(detail, style: t.bodySmall?.copyWith(color: c.ink)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The empty screen: an unfilled ring with a flag in it, and the one action.
class GoalsEmpty extends StatelessWidget {
  const GoalsEmpty({super.key, required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpace.xl,
        horizontal: AppSpace.l,
      ),
      child: Column(
        children: [
          ExcludeSemantics(
            child: ProgressRing(
              value: 0.0,
              color: c.hero,
              size: 112,
              stroke: 8,
              child: Icon(LucideIcons.flag, size: 36, color: c.ink2),
            ),
          ),
          const SizedBox(height: AppSpace.l),
          Text(
            'No goals yet',
            style: t.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Pick something to save toward and put a little aside at a time.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.l),
          FilledButton(onPressed: onAdd, child: const Text('Add a goal')),
        ],
      ),
    );
  }
}

/// Loading: the hero and two goals as shapes, so the real content lands where
/// they were.
class GoalsSkeleton extends StatelessWidget {
  const GoalsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Skeleton(height: 168, radius: AppRadii.xl),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 108, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 108, radius: AppRadii.lg),
      ],
    );
  }
}

/// A goal's face: its emoji inside a ring that sweeps to the progress. Gold
/// once the goal is reached.
class GoalRing extends StatelessWidget {
  const GoalRing({super.key, required this.goal, this.size = 68});
  final SavingsGoal goal;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = goal.reached ? RowColors.yellow : c.hero;
    return ProgressRing(
      value: goal.reached ? 1 : goal.progress,
      color: color,
      size: size,
      stroke: 5,
      // A drawing inside a fixed ring: it does not grow with the text size.
      child: Text(
        goal.icon ?? '🎯',
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: size * 0.4),
      ),
    );
  }
}

/// Two soft fields of colour behind the hero. Still on purpose: the figure is
/// the one thing that moves here (it counts up), and a looping backdrop would
/// also keep every test from settling.
class _Field extends StatelessWidget {
  const _Field({
    required this.a,
    required this.b,
    required this.strength,
    required this.child,
  });
  final Color a;
  final Color b;
  final double strength;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 36, sigmaY: 36),
            child: CustomPaint(painter: _FieldPainter(a, b, strength)),
          ),
        ),
        child,
      ],
    );
  }
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.a, this.b, this.strength);
  final Color a;
  final Color b;
  final double strength;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawCircle(
      Offset(s.width * 0.3, s.height * 0.2),
      s.shortestSide * 0.55,
      Paint()..color = a.withValues(alpha: strength),
    );
    canvas.drawCircle(
      Offset(s.width * 0.75, s.height * 0.9),
      s.shortestSide * 0.5,
      Paint()..color = b.withValues(alpha: strength),
    );
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      old.a != a || old.b != b || old.strength != strength;
}
