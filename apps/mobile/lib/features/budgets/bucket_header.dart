import 'package:flutter/material.dart';

import '../../core/api/plan_api.dart';
import '../../shared/scale.dart';
import '../../theme/tokens.dart';
import '../plan/plan_look.dart';

/// A bucket's heading on the Budgets screen when the split is on (ADR 0036): its colour dot, name and a subtotal
/// line (what is spent in the whole bucket, and how much of its target no budget covers).
class BucketHeader extends StatelessWidget {
  const BucketHeader({
    super.key,
    required this.bucket,
    required this.limitsInBucket,
    required this.count,
    required this.plan,
    required this.hidden,
    this.top = AppSpace.xl,
  });
  final Bucket? bucket;

  /// Sum of the active budget limits in this bucket.
  final int limitsInBucket;

  /// Budgets in this bucket (the Not sorted caption counts them: the hero above already says spent of planned).
  final int count;
  final MoneyPlan plan;
  final bool hidden;

  /// Space above: 32 between sections, less right under the hero (its own gap counts).
  final double top;

  String? _subtotal() {
    final split = plan.split;
    final inBudgets = limitsInBucket;
    switch (bucket) {
      case Bucket.need:
        return '${planMoney(plan.spentNeeds, hidden)} spent, budgets ${planMoney(split?.needs.inBudgets ?? inBudgets, hidden)}';
      case Bucket.want:
        final f = split?.wants;
        if (f == null) return '${planMoney(plan.spentWants, hidden)} spent, budgets ${planMoney(inBudgets, hidden)}';
        final rest = f.notInBudget;
        return rest >= 0
            ? '${planMoney(plan.spentWants, hidden)} spent, ${planMoney(rest, hidden)} not in a budget'
            : '${planMoney(plan.spentWants, hidden)} spent, budgets ${planMoney(f.inBudgets, hidden)}';
      case Bucket.savings:
        return '${planMoney(plan.saved, hidden)} saved';
      case null:
        return count == 1 ? '1 budget' : '$count budgets';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final sub = _subtotal();
    // Title at the 16 edge like any section header; the bucket dot follows the name (R10).
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: AppSpace.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Semantics(header: true, child: Text(bucket?.plural ?? 'Not sorted', style: t.titleSmall)),
              ),
              const SizedBox(width: AppSpace.s),
              Container(
                width: scaledIconSize(context, 10),
                height: scaledIconSize(context, 10),
                decoration: BoxDecoration(color: bucketColor(c, bucket), shape: BoxShape.circle),
              ),
            ],
          ),
          if (sub != null) Text(sub, style: t.bodySmall?.copyWith(color: c.ink2)),
        ],
      ),
    );
  }
}
