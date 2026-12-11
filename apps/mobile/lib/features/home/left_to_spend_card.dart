import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/plan_api.dart';
import '../../core/plan_text.dart';
import '../../shared/premium.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../plan/plan_hero.dart' show RoughLine;
import '../plan/plan_look.dart';

/// Overview's "Left to spend" card (ADR 0036), in place of the Spend limit card once a plan exists and no daily limit
/// wins (`usesDailyLimit`, the server's word; then `home_screen.dart` shows the limit card with [planLimitNote]).
/// Left today and this month, today's spending against the day's figure, about how much a day, the wants line with
/// the split on, where the figure comes from, and why it is rough. Over plan (the server's `overBy`): "₹2,300 more
/// than planned", no per-day line, never red. Tapping opens "How this is worked out". [hidden] masks every figure.
/// Every figure comes from the server; the card only formats them.
class LeftToSpendCard extends StatelessWidget {
  const LeftToSpendCard({super.key, required this.plan, required this.hidden, required this.onTap});
  final PlanSummary plan;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final over = plan.over;
    final leftToday = plan.leftToday;
    final perDay = perDayText(plan.perDay, plan.daysLeft, hidden: hidden);
    final why = confidenceLine(plan.confidence, hidden: hidden);
    final basis = why == null ? basisText(plan.basis) : null;
    final wants = plan.wants;

    // The web's words: "₹610 left today", or "₹200 past today's ₹990".
    final todayText = leftToday == null
        ? null
        : leftToday >= 0
        ? '${planMoney(leftToday, hidden)} left today'
        : "${planMoney(-leftToday, hidden)} past today's ${planMoney(plan.perDay ?? 0, hidden)}";
    final monthText = '${planMoney(plan.leftToSpend, hidden)} this month';
    final overText = '${planMoney(plan.overBy ?? 0, hidden)} more than planned';

    final spoken = [
      if (over) '$overText this month. ${nextMonthText(plan.daysLeft)}' else 'Left to spend, $monthText',
      if (!over && todayText != null) todayText,
      if (!over) ?perDay,
      if (wants != null) wantsLine(target: wants.target, spent: wants.spent, hidden: hidden),
      ?basis,
      ?why?.text,
    ].join('. ');

    return Slab(
      tint: c.hero,
      onTap: onTap,
      semanticLabel: '$spoken. Shows how this is worked out',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text('Left to spend', style: t.titleSmall)),
              Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
            ],
          ),
          const SizedBox(height: AppSpace.s),
          if (over) ...[
            Text(overText, style: moneyStyle(context, size: 24)),
            Text('This month. ${nextMonthText(plan.daysLeft)}', style: t.bodyMedium?.copyWith(color: c.ink2)),
          ] else ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AppSpace.m,
              runSpacing: AppSpace.xs,
              children: [
                if (todayText != null) Text(todayText, style: moneyStyle(context, size: 24)),
                Text(
                  monthText,
                  style: todayText == null ? moneyStyle(context, size: 24) : t.bodyMedium?.copyWith(color: c.ink2),
                ),
              ],
            ),
            if (plan.perDay case final day? when day > 0 && leftToday != null) ...[
              const SizedBox(height: AppSpace.s),
              GlowBar(value: barFill(plan.spentToday, day), color: c.hero, height: 6),
              const SizedBox(height: AppSpace.xs),
              Text(
                '${planMoney(plan.spentToday < 0 ? 0 : plan.spentToday, hidden)} spent today',
                style: t.bodySmall?.copyWith(color: c.ink2),
              ),
            ],
            if (perDay != null) ...[
              const SizedBox(height: AppSpace.s),
              Text(perDay, style: t.bodyMedium),
            ],
          ],
          if (wants != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              wantsLine(target: wants.target, spent: wants.spent, hidden: hidden),
              style: t.bodySmall?.copyWith(color: c.ink2),
            ),
          ],
          if (basis != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(basis, style: t.bodySmall?.copyWith(color: c.ink2)),
          ],
          if (why != null) ...[
            const SizedBox(height: AppSpace.xs),
            RoughLine(text: why.text, to: why.to),
          ],
        ],
      ),
    );
  }
}

/// The note under the Spend limit card while a daily limit wins over the plan (`usesDailyLimit`): the web's words,
/// "Your daily limit is used here instead of your plan. ₹11,530 left to spend this month."
String planLimitNote(PlanSummary plan, {required bool hidden}) {
  final figure = plan.over
      ? '${planMoney(plan.overBy!, hidden)} more than planned'
      : '${planMoney(plan.leftToSpend, hidden)} left to spend';
  return 'Your daily limit is used here instead of your plan. $figure this month.';
}
