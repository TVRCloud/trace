import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/plan.dart';
import '../../core/plan_text.dart';
import '../../core/providers.dart';
import '../../shared/premium.dart';
import '../../shared/skeleton.dart';
import '../../shared/sized_skeleton.dart';
import '../../theme/tokens.dart';
import '../activity/add_transaction_flow.dart';
import '../../core/dates.dart';

/// Early in a new month (the first [monthEndDays] days), when last month ended with money left: "November ended
/// with ₹6,200 left. Did you move it to savings?" with Record a transfer (New entry as a transfer, the amount filled
/// in, to the first account that counts as savings) and Not now. Trace records money, it doesn't move it. Answered
/// once per month (kept on the phone). Nothing shows while last month loads or when it failed: this is a nudge,
/// not data the page needs.
class MonthEndCard extends ConsumerWidget {
  const MonthEndCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final ask = monthEndToAsk(today, ref.watch(monthEndDismissedProvider));
    if (ask == null) return const SizedBox.shrink();
    final month = DateTime(int.parse(ask.substring(0, 4)), int.parse(ask.substring(5, 7)));
    final plan = ref.watch(planProvider(month));
    // Last month is still on its way: the card's room is held (a skeleton of it), so what sits below does not move
    // when it lands. Settled with nothing to say (failed, no money left over): nothing, as before.
    if (!plan.hasValue && plan.isLoading) return _CardSkeleton(month: ask);
    final last = plan.value;
    final left = last?.leftToSpend;
    if (last == null || left == null || left <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.m),
      child: _Card(month: ask, left: left, hidden: ref.watch(balanceHiddenProvider)),
    );
  }
}

/// The card as bars: the real card laid out from a typical figure sets the size (the question wraps and the buttons
/// stack as they will at the text size), a slab of bars is drawn over it.
class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton({required this.month});
  final String month;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.m),
    child: SkeletonRegion(
      label: 'Loading',
      child: SizedSkeleton(
        sample: _Card(month: month, left: 620000, hidden: false),
        skeleton: Slab(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [SkeletonText(style: Theme.of(context).textTheme.bodyLarge, widths: const [1, 0.6])],
          ),
        ),
      ),
    ),
  );
}

class _Card extends ConsumerWidget {
  const _Card({required this.month, required this.left, required this.hidden});
  final String month;
  final int left;
  final bool hidden;

  Future<void> _record(BuildContext context, WidgetRef ref) async {
    final accounts = ref.read(accountsProvider).value ?? const [];
    final to = accounts.where((a) => a.countsAsSavings).firstOrNull;
    final dismiss = ref.read(monthEndDismissedProvider.notifier);
    final added = await addTransactionFlow(context, kind: 'transfer', toAccountId: to?.id, amount: left);
    if (added) dismiss.dismiss(month);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final text = monthEndText(month, left, hidden: hidden);
    return Slab(
      tint: RowColors.green,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            text,
            style: t.bodyLarge?.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpace.m),
          Wrap(
            spacing: AppSpace.s,
            runSpacing: AppSpace.s,
            children: [
              FilledButton(
                key: const Key('recordTransfer'),
                onPressed: () => _record(context, ref),
                style: FilledButton.styleFrom(minimumSize: const Size(0, AppSizes.fieldTarget)),
                child: const Text('Record a transfer'),
              ),
              TextButton(
                onPressed: () => ref.read(monthEndDismissedProvider.notifier).dismiss(month),
                style: TextButton.styleFrom(minimumSize: const Size(0, AppSizes.fieldTarget)),
                child: const Text('Not now'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
