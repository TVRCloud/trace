import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/plan_api.dart';
import '../../core/money.dart';
import '../../core/plan_text.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/scale.dart' show scaledIconSize;
import '../../shared/widgets/rows.dart' show RoundIconButton;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'breakdown_sheet.dart';
import 'plan_look.dart';
import 'plan_setup_sheet.dart';
import '../../core/dates.dart';

/// Plan's one bold thing (ADR 0036): Left to spend this month, about how much a day, how sure the figure is, and
/// the way into "How this is worked out". Over plan the figure stays in ink ("₹2,300 more than planned"), never red.
class PlanLeftHero extends StatelessWidget {
  const PlanLeftHero({super.key, required this.plan, required this.month, required this.current, required this.hidden});
  final MoneyPlan plan;
  final DateTime month;

  /// The month shown is this month (a past month has no per-day figure and says "in November").
  final bool current;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // The server says when the month is over plan and by how much (`overBy`); the app only shows it.
    final over = plan.over;
    final left = over ? -plan.overBy! : (plan.leftToSpend ?? 0);
    final caption = leftCaption(left, current ? null : plan.month);
    final perDay = current ? perDayText(plan.perDay, plan.daysLeft, hidden: hidden) : null;
    final next = current && over ? nextMonthText(plan.daysLeft) : null;
    final basis = basisText(plan.basis);
    final why = confidenceLine(plan.confidence, partialFrom: plan.partialFrom, hidden: hidden);
    final figure = HeroFigure(
      text: planMoney(left.abs(), hidden),
      paise: hidden ? null : left.abs(),
      format: formatRupees,
      style: moneyFor(context, MoneySize.hero, color: c.ink),
    );
    final spoken = [
      if (over) '${planSpoken(-left, hidden)} $caption' else '$caption, ${planSpoken(left, hidden)}',
      ?perDay,
      ?next,
      ?basis,
      ?why?.text,
    ].join('. ');
    return HeroCard(
      tint: HeroTint.plan,
      onTap: () => showPlanBreakdown(context, month: month),
      semanticLabel: '$spoken. Shows how this is worked out',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!over) Text(caption, style: t.bodyMedium?.copyWith(color: c.ink2)),
          if (!over) const SizedBox(height: AppSpace.xs),
          figure,
          if (over) ...[
            const SizedBox(height: 2),
            Text(caption, style: t.bodyMedium?.copyWith(color: c.ink2)),
          ],
          if (perDay != null || next != null) ...[
            const SizedBox(height: AppSpace.s),
            Text(perDay ?? next!, style: t.titleSmall),
          ],
          if (basis != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(basis, style: t.bodySmall?.copyWith(color: c.ink2)),
          ],
          if (why != null) ...[
            const SizedBox(height: AppSpace.s),
            RoughLine(text: why.text, to: why.to),
          ],
          const SizedBox(height: AppSpace.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
            child: Row(
              children: [
                Flexible(child: Text('How this is worked out', style: t.labelLarge?.copyWith(color: c.ink, fontWeight: FontWeight.w500))),
                const SizedBox(width: 2),
                Icon(LucideIcons.chevronRight, size: scaledIconSize(context, 16), color: c.ink),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The reason the figure is an estimate ("Not counted yet: …"), with a small amber dot that says the figure may move;
/// TalkBack reads "Estimate." first. Tapping it goes where the fix is (Review), when there
/// is one; the categories case opens the plan setup.
class RoughLine extends StatelessWidget {
  const RoughLine({super.key, required this.text, required this.to});
  final String text;
  final ConfidenceTarget to;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final line = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c.amber, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: AppSpace.s),
        Expanded(child: Text(text, style: t.bodySmall?.copyWith(color: c.ink2))),
        if (to != ConfidenceTarget.none) Icon(LucideIcons.chevronRight, size: scaledIconSize(context, 16), color: c.ink3),
      ],
    );
    if (to == ConfidenceTarget.none) return Semantics(label: 'Estimate. $text', excludeSemantics: true, child: line);
    return Semantics(
      button: true,
      label: 'Estimate. $text',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptics.select();
          if (to == ConfidenceTarget.review) {
            context.push('/review');
          } else {
            showPlanSetup(context);
          }
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
          child: Align(alignment: Alignment.centerLeft, child: line),
        ),
      ),
    );
  }
}

/// No figure yet (no take-home pay, no income history, no budgets): the invitation into the setup sheet.
class PlanInviteHero extends StatelessWidget {
  const PlanInviteHero({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return HeroCard(
      tint: HeroTint.plan,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Plan your month', style: t.titleLarge),
          const SizedBox(height: AppSpace.xs),
          Text("Add your take-home pay to see what's left to spend.", style: t.bodyMedium),
          const SizedBox(height: AppSpace.m),
          FilledButton(
            key: const Key('seeLeftToSpend'),
            onPressed: () => showPlanSetup(context),
            style: FilledButton.styleFrom(minimumSize: const Size(0, AppSizes.fieldTarget)),
            child: const Text("See what's left to spend"),
          ),
        ],
      ),
    );
  }
}

/// Months on Plan: ‹ December 2026 ›; forward stops at this month.
class PlanMonthBar extends StatelessWidget {
  const PlanMonthBar({super.key, required this.month, required this.onShift});
  final DateTime month;
  final ValueChanged<int> onShift;

  static const _names = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = zonedNowOf(context);
    final current = month.year == now.year && month.month == now.month;
    final label = '${_names[month.month - 1]} ${month.year}';
    // Round buttons, as Weekly recap (audit L2): 44 to 48 dp discs, the label between them.
    // 12 under the buttons, the sibling gap: the round buttons' edge sat on the hero card's top edge (re-audit R3).
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Row(
      children: [
        RoundIconButton(
          icon: LucideIcons.chevronLeft,
          tooltip: 'Previous month',
          onPressed: () {
            Haptics.select();
            onShift(-1);
          },
        ),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.fast),
              child: Text(label, key: ValueKey(label), style: t.titleMedium, textAlign: TextAlign.center),
            ),
          ),
        ),
        RoundIconButton(
          icon: LucideIcons.chevronRight,
          tooltip: 'Next month',
          onPressed: current
              ? null
              : () {
                  Haptics.select();
                  onShift(1);
                },
        ),
      ],
      ),
    );
  }
}
