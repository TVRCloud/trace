import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/plan_api.dart';
import '../../core/plan_text.dart';
import '../../shared/premium.dart';
import '../../theme/tokens.dart';
import 'plan_look.dart';
import 'plan_setup_sheet.dart';

/// Needs, wants, savings (ADR 0036): one bar per bucket (spent or saved of its target), a pace tick on wants only
/// (needs are lumpy, savings shows progress), what is not sorted, then one line on pace and savings. Budgets that add
/// up to more than a bucket's target get a soft line; nothing is red and nothing is blocked.
class SplitCard extends StatelessWidget {
  const SplitCard({super.key, required this.plan, required this.split, required this.hidden, required this.current});
  final MoneyPlan plan;
  final PlanSplit split;
  final bool hidden;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final w = split.wants;
    final pace = current && w.paceSpent != null && w.target > 0 ? (w.paceSpent! / w.target).clamp(0.0, 1.0) : null;
    final soft = [
      ?overTargetText(
        'needs',
        inBudgets: split.needs.inBudgets,
        target: split.needs.target,
        percent: split.needsPercent,
        hidden: hidden,
      ),
      ?overTargetText('wants', inBudgets: w.inBudgets, target: w.target, percent: split.wantsPercent, hidden: hidden),
    ];
    final footer = [
      if (current && w.paceSpent != null) wantsPaceText(ahead: w.ahead, hidden: hidden),
      savingsText(
        target: split.savings.target,
        saved: split.savings.spent,
        reached: split.savings.reached,
        hidden: hidden,
      ),
    ].join(' ');
    return Slab(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: Text('Needs, wants, savings', style: t.titleSmall)),
                    Text(
                      split.label,
                      style: t.bodySmall?.copyWith(color: c.ink2, fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Change split',
                onPressed: () => showPlanSetup(context),
                icon: Icon(LucideIcons.slidersHorizontal, size: 18, color: c.ink2),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          _BucketBar(bucket: Bucket.need, figures: split.needs, hidden: hidden),
          const SizedBox(height: AppSpace.m),
          _BucketBar(bucket: Bucket.want, figures: w, hidden: hidden, pace: pace),
          const SizedBox(height: AppSpace.m),
          _BucketBar(bucket: Bucket.savings, figures: split.savings, hidden: hidden, word: 'Saved'),
          if (plan.spentUnsorted > 0) ...[
            const SizedBox(height: AppSpace.s),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.s,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: bucketColor(null), shape: BoxShape.circle),
                ),
                Text('Not sorted ${planMoney(plan.spentUnsorted, hidden)}', style: t.bodyMedium?.copyWith(color: c.ink2)),
                TextButton(
                  onPressed: () => showPlanSetup(context),
                  style: TextButton.styleFrom(minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget)),
                  child: const Text('Sort these'),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpace.m),
          Text(footer, style: t.bodyMedium),
          for (final line in soft) ...[
            const SizedBox(height: AppSpace.s),
            Text(line, style: t.bodySmall?.copyWith(color: c.ink2)),
            Wrap(
              spacing: AppSpace.s,
              children: [
                TextButton(
                  onPressed: () => showPlanSetup(context),
                  style: TextButton.styleFrom(minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget)),
                  child: const Text('Change split'),
                ),
                TextButton(
                  onPressed: () => context.push('/plan/budgets'),
                  style: TextButton.styleFrom(minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget)),
                  child: const Text('Edit budgets'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _BucketBar extends StatelessWidget {
  const _BucketBar({required this.bucket, required this.figures, required this.hidden, this.pace, this.word});
  final Bucket bucket;
  final BucketFigures figures;
  final bool hidden;

  /// Where wants would be by today (0 to 1), drawn as a tick.
  final double? pace;

  /// The row's word when it is not the bucket's ("Saved").
  final String? word;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final name = word ?? bucket.plural;
    final amount = '${planMoney(figures.spent, hidden)} of ${planMoney(figures.target, hidden)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: AppSpace.s,
          children: [
            Text(name, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            Text(amount, style: t.bodyMedium?.copyWith(color: c.ink2, fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        GlowBar(
          value: barFill(figures.spent, figures.target),
          color: bucketColor(bucket),
          height: 8,
          marks: [?pace],
          semanticLabel:
              '$name, ${planSpoken(figures.spent, hidden)} of ${planSpoken(figures.target, hidden)}'
              '${pace == null ? '' : ', the tick marks where an even pace would be by today'}',
        ),
      ],
    );
  }
}

/// The split is off: one quiet row into the setup.
class SplitInviteRow extends StatelessWidget {
  const SplitInviteRow({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Slab(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
      onTap: () => showPlanSetup(context),
      semanticLabel: 'Split your pay into needs, wants and savings',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget - AppSpace.m),
        child: Row(
          children: [
            for (final b in Bucket.values)
              Padding(
                padding: const EdgeInsets.only(right: 3),
                child: Container(
                  width: 6,
                  height: 22,
                  decoration: BoxDecoration(color: bucketColor(b), borderRadius: BorderRadius.circular(3)),
                ),
              ),
            const SizedBox(width: AppSpace.m),
            Expanded(child: Text('Split your pay into needs, wants and savings', style: t.bodyMedium)),
            Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
          ],
        ),
      ),
    );
  }
}
