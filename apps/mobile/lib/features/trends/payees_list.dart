import 'package:flutter/material.dart';

import '../../core/api/trends_api.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../theme/app_theme.dart' show rowTitleStyle;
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
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Top places you paid'),
        if (payees.isEmpty)
          Text('No payments in this period.', style: t.bodyMedium)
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
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final amount = Text(
                              planMoney(p.amount, hidden),
                              style: rowTitleStyle(context),
                              textAlign: stacked ? TextAlign.start : TextAlign.end,
                            );
                            return Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.name, style: rowTitleStyle(context)),
                                      Text(paymentsLabel(p.count), style: t.bodySmall),
                                      // The one trailing rule: past 1.3x text the amount drops under the name.
                                      if (stacked) ...[const SizedBox(height: 2), amount],
                                    ],
                                  ),
                                ),
                                if (!stacked) ...[
                                  const SizedBox(width: AppSpace.m),
                                  ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * 0.4), child: amount),
                                ],
                              ],
                            );
                          },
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
