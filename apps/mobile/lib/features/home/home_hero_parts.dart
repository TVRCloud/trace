import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/overview_api.dart' show OverviewDay;
import '../../core/month_pace.dart';
import '../../shared/motion.dart';
import '../../shared/scale.dart' show scaledIconSize;
import '../../theme/tokens.dart';

/// "Plan your month" goes to the Plan tab.
void goToPlan(BuildContext context) => context.go('/plan');

/// The small corner eye: an open eye while amounts show, the crossed eye while they are hidden. A 48dp touch target
/// around an 18px Lucide icon.
class HeroEye extends StatelessWidget {
  const HeroEye({super.key, required this.hidden, required this.onPressed});
  final bool hidden;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IconButton(
      tooltip: hidden ? 'Show amounts' : 'Hide amounts',
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      // The glyph's right edge lines up with the card's content edge (and the chevron below); the 48 target stays.
      alignment: AlignmentDirectional.topEnd,
      style: IconButton.styleFrom(
        fixedSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget),
        minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget),
      ),
      icon: AnimatedSwitcher(
        duration: Motion.of(context, Motion.fast),
        transitionBuilder: (w, a) => FadeTransition(opacity: a, child: w),
        child: Icon(hidden ? LucideIcons.eyeOff : LucideIcons.eye, key: ValueKey(hidden), size: scaledIconSize(context, 18), color: c.heroInk2),
      ),
    );
  }
}

/// The month as an 8px track: grey is what is spent, the ember tick is where today should end. Left of the tick is
/// under pace. Drawn the same with amounts hidden (it carries no figures). Never red: over the month the grey fills the
/// track.
class MonthTrack extends StatelessWidget {
  const MonthTrack({super.key, required this.pace});
  final MonthPace? pace;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = pace;
    final today = p?.todayFraction ?? 0;
    return ExcludeSemantics(
      child: SizedBox(
        height: 8,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: c.heroInk.withValues(alpha: 0.065), borderRadius: BorderRadius.circular(4)),
                  ),
                ),
                if (p != null)
                  Positioned.fill(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: p.spentFraction),
                        duration: Motion.of(context, Motion.slow),
                        curve: Motion.out,
                        builder: (_, f, _) => Container(
                          width: w * f,
                          decoration: BoxDecoration(color: c.heroHomeBar, borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                    ),
                  ),
                if (p != null)
                  PositionedDirectional(
                    start: w * today - 1.5,
                    top: -6,
                    child: Container(
                      key: const ValueKey('pace-tick'),
                      width: 3,
                      height: 20,
                      decoration: BoxDecoration(
                        color: c.heroHomeToday,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: [BoxShadow(color: c.card, spreadRadius: 2)],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// This week's bars without a plan: one per day, today's in ember, days to come as a short stub. Decorative: the figure
/// above says it all.
class WeekBars extends StatelessWidget {
  const WeekBars({super.key, required this.days, required this.today});
  final List<OverviewDay> days;
  final String today;

  static const maxBar = 32.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final scale = MediaQuery.textScalerOf(context);
    final labelSize = scale.scale(Theme.of(context).textTheme.labelSmall?.fontSize ?? 12);
    final past = days.where((d) => !d.future).map((d) => d.spent);
    final top = past.fold<int>(1, (a, b) => b > a ? b : a);
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(height: 1, color: c.heroInk2);
    return ExcludeSemantics(
      child: SizedBox(
        height: maxBar + AppSpace.xs + labelSize + 3,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, d) in days.indexed) ...[
              if (i > 0) const SizedBox(width: AppSpace.xs),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      key: ValueKey('week-bar-${d.date}'),
                      height: d.future ? 4 : (d.spent / top * maxBar).clamp(4.0, maxBar),
                      decoration: BoxDecoration(
                        color: d.future ? c.heroInk.withValues(alpha: 0.065) : (d.date == today ? c.heroHomeToday : c.heroHomeBar),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(2)),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      _letter(d.date),
                      style: d.date == today ? labelStyle?.copyWith(color: c.heroInk, fontWeight: FontWeight.w600) : labelStyle,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _letter(String date) {
    final d = DateTime.tryParse(date);
    return d == null ? '' : 'MTWTFSS'[d.weekday - 1];
  }
}

/// The inset "Plan your month" row: the action, the reason and a chevron.
class PlanRow extends StatelessWidget {
  const PlanRow({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // A quiet well on the card: one graphite step in both themes (no wash behind it).
    final inset = c.card2;
    return Semantics(
      button: true,
      container: true,
      label: 'Plan your month. See what you can spend each day',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: inset,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.m).copyWith(left: AppSpace.gutter),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Plan your month', style: t.titleSmall?.copyWith(color: c.ink)),
                      Text('See what you can spend each day', style: t.bodySmall?.copyWith(color: c.heroInk2)),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s),
                Icon(LucideIcons.chevronRight, size: scaledIconSize(context, 16), color: c.link),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
