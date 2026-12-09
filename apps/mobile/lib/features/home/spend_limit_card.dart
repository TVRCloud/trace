import 'package:flutter/material.dart';

import '../../core/api/overview_api.dart';
import '../../core/money.dart';
import '../../shared/premium.dart';
import '../../theme/tokens.dart';

/// What is left of the daily and weekly spend limits, each with a thin bar that turns to the expense colour when
/// the limit is passed. Shown only when at least one limit is set; [hidden] masks every figure (Hide balance).
class SpendLimitCard extends StatelessWidget {
  const SpendLimitCard({super.key, required this.limits, required this.hidden});
  final OverviewLimits limits;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final rows = [
      if (limits.daily case final d?)
        _LimitRow(label: 'Today', limit: d, hidden: hidden),
      if (limits.weekly case final w?)
        _LimitRow(label: 'This week', limit: w, hidden: hidden),
    ];
    return Slab(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Spend limit', style: Theme.of(context).textTheme.titleSmall),
          for (final r in rows) ...[const SizedBox(height: AppSpace.m), r],
        ],
      ),
    );
  }
}

class _LimitRow extends StatelessWidget {
  const _LimitRow({
    required this.label,
    required this.limit,
    required this.hidden,
  });
  final String label;
  final SpendLimit limit;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    String money(int p) => hidden ? hiddenMoney() : formatLimit(p);
    final over = limit.over;
    final figure = over
        ? '${money(-limit.left)} over'
        : '${money(limit.left)} left';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: AppSpace.s,
          children: [
            Text(label, style: t.bodyMedium?.copyWith(color: c.ink2)),
            Text(
              figure,
              style: t.titleSmall?.copyWith(color: over ? c.expense : c.ink),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        GlowBar(
          value: limit.used,
          color: over ? c.expense : c.link,
          height: 6,
          semanticLabel: hidden
              ? '$label, amounts hidden'
              : '$label, ${over ? '${spokenPaise(-limit.left)} over' : '${spokenPaise(limit.left)} left'} of ${spokenPaise(limit.limit)}',
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          '${money(limit.spent)} of ${money(limit.limit)}',
          style: t.bodySmall?.copyWith(color: c.ink2),
        ),
      ],
    );
  }
}
