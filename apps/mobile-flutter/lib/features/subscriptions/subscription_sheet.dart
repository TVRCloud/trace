import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/subscriptions_api.dart';
import '../../core/money.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'subscriptions_look.dart';

/// What one subscription is: what it costs, how often, when it was last and
/// will next be charged, and the choice (confirm, dismiss, put back). [onSet]
/// does the change; the sheet closes once it is called.
Future<void> showSubscriptionSheet(
  BuildContext context, {
  required Subscription subscription,
  required void Function(SubscriptionStatus to) onSet,
}) {
  return showAppSheet<void>(
    context,
    builder: (ctx) =>
        SubscriptionSheet(subscription: subscription, onSet: onSet),
  );
}

class SubscriptionSheet extends StatelessWidget {
  const SubscriptionSheet({
    super.key,
    required this.subscription,
    required this.onSet,
  });
  final Subscription subscription;
  final void Function(SubscriptionStatus to) onSet;

  void _choose(BuildContext context, SubscriptionStatus to) {
    Navigator.of(context).pop();
    onSet(to);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final s = subscription;
    final now = DateTime.now();
    final status = switch (s.status) {
      SubscriptionStatus.confirmed => 'Confirmed',
      SubscriptionStatus.dismissed => 'Dismissed',
      SubscriptionStatus.detected =>
        s.active ? 'To review' : 'Stopped charging',
    };
    final facts = <(String, String)>[
      ('Each charge', formatRupees(s.amount)),
      if (s.priceMoved) ('Latest charge', formatRupees(s.lastAmount)),
      ('Per month', formatRupees(s.monthlyCost)),
      ('How often', cadenceLabel(s.cadence)),
      ('Seen', '${s.occurrences} ${s.occurrences == 1 ? 'time' : 'times'}'),
      if (s.firstDate != null) ('Since', chargeDate(s.firstDate!, now)),
      if (s.lastDate != null) ('Last charge', chargeDate(s.lastDate!, now)),
      ('Next', nextText(s, now)),
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          AppSpace.l,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(
              title: 'Subscription',
              trailing: SheetAction(
                'Done',
                strong: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(height: AppSpace.s),
            Row(
              children: [
                CategoryTile(category: s.category, size: 56),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.merchant,
                        style: t.titleLarge,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(status, style: t.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.l),
            Semantics(
              label: '${spokenPaise(s.yearlyCost)} a year',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Costs you a year', style: t.bodyMedium),
                  const SizedBox(height: AppSpace.xs),
                  HeroFigure(
                    text: formatRupees(s.yearlyCost),
                    paise: s.yearlyCost,
                    format: formatRupees,
                    style: displayMoney(context, size: 36),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.m),
            GroupedSection(
              dividerIndent: AppSpace.gutter,
              children: [
                for (final (k, v) in facts) ListRow(title: k, value: v),
              ],
            ),
            if (s.priceMoved)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s),
                child: InlineMessage(
                  warn: s.lastAmount > s.amount,
                  icon: s.lastAmount > s.amount
                      ? LucideIcons.trendingUp
                      : LucideIcons.trendingDown,
                  message:
                      'The latest charge was ${s.lastAmount > s.amount ? 'higher' : 'lower'} than usual (${formatRupees(s.lastAmount)} instead of ${formatRupees(s.amount)}).',
                ),
              ),
            const SizedBox(height: AppSpace.l),
            if (s.status != SubscriptionStatus.confirmed)
              FilledButton.icon(
                onPressed: () => _choose(context, SubscriptionStatus.confirmed),
                icon: const Icon(LucideIcons.check, size: 20),
                label: const Text('Confirm'),
              ),
            if (s.status == SubscriptionStatus.detected) ...[
              const SizedBox(height: AppSpace.s),
              OutlinedButton(
                onPressed: () => _choose(context, SubscriptionStatus.dismissed),
                child: const Text('Dismiss'),
              ),
            ],
            if (s.status == SubscriptionStatus.confirmed) ...[
              OutlinedButton(
                onPressed: () => _choose(context, SubscriptionStatus.dismissed),
                child: const Text('Dismiss'),
              ),
              const SizedBox(height: AppSpace.xs),
              TextButton(
                onPressed: () => _choose(context, SubscriptionStatus.detected),
                child: const Text('Move back to review'),
              ),
            ],
            if (s.status == SubscriptionStatus.dismissed) ...[
              const SizedBox(height: AppSpace.xs),
              TextButton(
                onPressed: () => _choose(context, SubscriptionStatus.detected),
                child: const Text('Put back'),
              ),
            ],
            const SizedBox(height: AppSpace.xs),
            Text(
              s.status == SubscriptionStatus.dismissed
                  ? 'A dismissed subscription is not counted in what you pay.'
                  : 'Found from your expenses. Dismiss it if it is not a subscription.',
              style: t.bodySmall?.copyWith(color: c.ink3),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
