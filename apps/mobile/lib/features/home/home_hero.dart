import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/overview_api.dart' show Overview;
import '../../core/api/plan_api.dart';
import '../../core/money.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../plan/plan_look.dart';

/// What Home's one hero says: the label, the big figure and the quiet line under it. Pure, so the wording is tested
/// without drawing anything. With a plan (ADR 0036) it is Left to spend today ("Past today's amount" once today's
/// figure is used, "More than planned" when the month is over, the month's figure when there is no per-day one);
/// without a plan it is what was spent this week against the same days last week.
class HomeHeroText {
  const HomeHeroText({required this.label, required this.figure, this.line, this.note});

  /// Above the figure: "Left to spend today".
  final String label;

  /// The big figure in paise (never negative).
  final int figure;

  /// Under the figure: "₹9,400 left this month", or the comparison with last week.
  final String? line;

  /// Only without a plan: the line is a comparison, drawn with a direction icon (`less` true when spending is down).
  final ({bool less})? note;

  static HomeHeroText of(Overview o, {required bool hidden}) {
    final plan = o.plan;
    if (plan == null) {
      final before = o.week.previousSpent;
      final spent = o.week.spent;
      final diff = spent - before;
      String? line;
      ({bool less})? note;
      if (spent == 0 && before == 0) {
        line = 'Nothing spent yet this week';
      } else if (before == 0) {
        line = 'Nothing was spent by now last week';
      } else if (diff == 0) {
        line = 'Same as by now last week';
      } else {
        final less = diff < 0;
        final amount = hidden ? (less ? 'Less' : 'More') : '${formatRupees(diff.abs())} ${less ? 'less' : 'more'}';
        line = '$amount than by now last week';
        note = (less: less);
      }
      return HomeHeroText(label: 'Spent this week', figure: spent, line: line, note: note);
    }
    final month = '${planMoney(plan.leftToSpend < 0 ? 0 : plan.leftToSpend, hidden)} left this month';
    if (plan.over) {
      return HomeHeroText(
        label: 'More than planned this month',
        figure: plan.overBy ?? 0,
        line: nextMonthLine(plan),
      );
    }
    final today = plan.leftToday;
    if (today == null) return HomeHeroText(label: 'Left to spend this month', figure: plan.leftToSpend);
    if (today >= 0) return HomeHeroText(label: 'Left to spend today', figure: today, line: month);
    return HomeHeroText(label: "Past today's amount", figure: -today, line: month);
  }

  static String nextMonthLine(PlanSummary plan) =>
      plan.daysLeft <= 0 ? 'Next month starts soon.' : 'Next month starts in ${plan.daysLeft} ${plan.daysLeft == 1 ? 'day' : 'days'}.';
}

/// Home's one hero, on the hero card: Left to spend today and, under it, what was spent this week. With no plan it is
/// the week's spending alone with a "Plan your month" link to the Plan tab. Tap opens the plan's breakdown (or the
/// month's figures without a plan). Hiding balances blanks every figure.
class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.overview,
    required this.hidden,
    required this.onToggleHidden,
    this.onTap,
  });
  final Overview overview;
  final bool hidden;
  final VoidCallback onToggleHidden;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final text = HomeHeroText.of(overview, hidden: hidden);
    final hasPlan = overview.plan != null;
    final big = displayMoney(context, size: 52, color: c.ink);
    final scale = MediaQuery.textScalerOf(context);
    final spoken = hidden ? '${text.label} hidden' : '${text.label}, ${spokenPaise(text.figure)}';

    final hide = HeroCard.control(
      child: IconButton(
        tooltip: hidden ? 'Show amounts' : 'Hide amounts',
        onPressed: onToggleHidden,
        style: IconButton.styleFrom(backgroundColor: c.ink.withValues(alpha: 0.1), minimumSize: const Size(44, 44)),
        icon: AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          transitionBuilder: (w, a) => FadeTransition(opacity: a, child: w),
          child: Icon(
            hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            key: ValueKey(hidden),
            size: 20,
            color: c.ink,
          ),
        ),
      ),
    );

    return HeroCard(
      onTap: onTap,
      semanticLabel: hasPlan ? 'Shows how this is worked out' : "Opens this month's breakdown",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(text.label, style: t.titleSmall?.copyWith(color: c.ink2)),
          const SizedBox(height: AppSpace.s),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  label: spoken,
                  excludeSemantics: true,
                  child: SizedBox(
                    height: big.fontSize! * 1.12 * scale.scale(1).clamp(1.0, 1.5),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: BlurSwitcher(
                        child: hidden
                            ? Text(hiddenMoney(), key: const ValueKey('hidden'), style: big)
                            : AnimatedMoney(
                                key: ValueKey(text.label),
                                paise: text.figure,
                                style: big,
                                format: formatRupees,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.s),
              hide,
            ],
          ),
          if (text.line case final line?) ...[
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                if (text.note case final n?) ...[
                  Icon(
                    n.less ? Icons.south_east_rounded : Icons.north_east_rounded,
                    size: 16,
                    color: n.less ? c.income : c.expense,
                  ),
                  const SizedBox(width: AppSpace.xs),
                ],
                Flexible(child: Text(line, style: t.bodyMedium?.copyWith(color: c.ink2))),
              ],
            ),
          ],
          if (hasPlan) ...[
            const SizedBox(height: AppSpace.gutter),
            Divider(color: c.ink.withValues(alpha: 0.12), height: 1),
            const SizedBox(height: AppSpace.m),
            Semantics(
              container: true,
              label: hidden ? 'Spent this week hidden' : 'Spent this week, ${spokenPaise(overview.week.spent)}',
              excludeSemantics: true,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.m,
                runSpacing: AppSpace.xs,
                children: [
                  Text('Spent this week', style: t.bodyMedium?.copyWith(color: c.ink2)),
                  Text(planMoney(overview.week.spent, hidden), style: moneyStyle(context, size: 20, color: c.ink)),
                ],
              ),
            ),
          ] else
            HeroCard.control(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => context.go('/plan'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.only(right: AppSpace.m),
                    minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget),
                  ),
                  child: const Text('Plan your month'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
