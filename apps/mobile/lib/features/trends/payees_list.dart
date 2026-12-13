import 'package:flutter/material.dart';

import '../../core/api/trends_api.dart';
import '../../theme/tokens.dart';
import '../plan/plan_look.dart';
import 'trends_text.dart';

/// The five payees that took the most in the selected period: name, number of payments, total. Not tappable: the
/// Transactions screen has no payee filter to open (search matches text, not a payee and a period).
class PayeesList extends StatelessWidget {
  const PayeesList({super.key, required this.payees, required this.hidden});
  final List<TrendsPayee> payees;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, AppSpace.xs, AppSpace.s),
          child: Semantics(
            header: true,
            child: Text('Top payees', style: t.titleMedium?.copyWith(color: c.ink2)),
          ),
        ),
        if (payees.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Text('No payees in this period.', style: t.bodyMedium),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.row)),
            child: Column(
              children: [
                for (final (i, p) in payees.take(5).indexed) ...[
                  if (i > 0) const Divider(indent: AppSpace.gutter, endIndent: AppSpace.gutter, height: 1),
                  Semantics(
                    label: '${p.name}, ${paymentsLabel(p.count)}, ${planSpoken(p.amount, hidden)}',
                    excludeSemantics: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: AppSizes.tapTarget - AppSpace.m),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name, style: t.titleSmall),
                                  Text(paymentsLabel(p.count), style: t.bodySmall),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpace.m),
                            Flexible(
                              child: Text(planMoney(p.amount, hidden), style: t.titleSmall, textAlign: TextAlign.end),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
