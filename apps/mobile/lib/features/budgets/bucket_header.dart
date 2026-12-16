import 'package:flutter/material.dart';

import '../../core/api/plan_api.dart';
import '../../theme/tokens.dart';
import '../plan/plan_look.dart';

/// A bucket's heading on the Budgets screen when the split is on (ADR 0036): its colour dot, name and a subtotal
/// line (what is spent in the whole bucket, and how much of its target no budget covers).
class BucketHeader extends StatelessWidget {
  const BucketHeader({
    super.key,
    required this.bucket,
    required this.limitsInBucket,
    required this.spentInBucket,
    required this.plan,
    required this.hidden,
  });
  final Bucket? bucket;

  /// Sum of the active budget limits in this bucket.
  final int limitsInBucket;

  /// Sum of what the active budgets in this bucket have spent (the Not sorted subtotal).
  final int spentInBucket;
  final MoneyPlan plan;
  final bool hidden;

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
        return '${planMoney(spentInBucket, hidden)} spent of ${planMoney(inBudgets, hidden)}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final sub = _subtotal();
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.s, AppSpace.xs, AppSpace.s),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: bucketColor(c, bucket), shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: AppSpace.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(bucket?.plural ?? 'Not sorted', style: t.titleSmall)),
                if (sub != null) Text(sub, style: t.bodySmall?.copyWith(color: c.ink2)),
              ],
            ),
          ),
        ],
      ),
        );
  }
}
