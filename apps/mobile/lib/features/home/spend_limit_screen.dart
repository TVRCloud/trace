import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/home.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/spend_limit.dart';
import '../../core/streak.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'spend_limit_card.dart';
import 'spend_limit_sheet.dart';
import 'streak_widgets.dart';

/// Plan > Spend limit: the one place the daily and weekly limit is changed.
/// Home only shows the gauge. A change applies from today; the history below
/// lists what was in force before, which is what earlier days are judged by.
class SpendLimitScreen extends ConsumerWidget {
  const SpendLimitScreen({super.key});

  Future<void> _edit(BuildContext context, HomeData home) async {
    Haptics.select();
    await showSpendLimitSheet(
      context,
      current: home.spendLimit,
      suggestions: [for (final e in home.byCategory) e.category],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final home = ref.watch(homeProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final streak = ref.watch(streakVisibleProvider)
        ? ref.watch(streakProvider).value
        : null;

    final h = home.value;
    if (h == null) {
      return DetailScaffold(
        title: 'Spend limit',
        children: [
          if (home.hasError)
            InlineMessage(
              message: "Couldn't load your spend limit.",
              icon: Icons.cloud_off_outlined,
              warn: true,
              action: TextButton(
                onPressed: () => ref.read(homeProvider.notifier).refresh(),
                child: const Text('Try again'),
              ),
            )
          else
            const Skeleton(height: 150, radius: AppRadii.lg),
        ],
      );
    }
    if (h.spendLimitSupport == SpendLimitSupport.unsupported) {
      return const DetailScaffold(
        title: 'Spend limit',
        children: [
          EmptyState(
            icon: Icons.system_update_alt_rounded,
            title: 'Update the server',
            message: 'This server is too old to set a spend limit from here.',
          ),
        ],
      );
    }

    final limit = h.spendLimit;
    final history = (limit?.history ?? const <LimitChange>[]).reversed.toList();
    String money(int? p) =>
        p == null ? 'No limit' : (hidden ? '••••' : formatRupees(p));
    String amounts(LimitChange e) {
      final parts = [
        if (e.dailyAmount != null) '${money(e.dailyAmount)} a day',
        if (e.weeklyAmount != null) '${money(e.weeklyAmount)} a week',
      ];
      return parts.isEmpty ? 'No limit' : parts.join(', ');
    }

    return DetailScaffold(
      title: 'Spend limit',
      onRefresh: () => ref.read(homeProvider.notifier).refresh(),
      children: [
        staggered(
          0,
          SpendLimitCard(
            limit: limit,
            hidden: hidden,
            streak: streak,
            onStreakTap: streak == null
                ? null
                : () => showStreakSheet(context, streak),
            onTap: () => _edit(context, h),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        staggered(
          1,
          FilledButton.icon(
            onPressed: () => _edit(context, h),
            icon: const Icon(LucideIcons.slidersHorizontal, size: 18),
            label: Text(
              limit?.hasAnyLimit == true ? 'Change limit' : 'Set a limit',
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Text(
            'Changes apply from today. Earlier days keep the limit they had.',
            style: t.bodySmall?.copyWith(color: c.ink2),
          ),
        ),
        if (history.isNotEmpty)
          staggered(
            2,
            GroupedSection(
              header: 'History',
              children: [
                for (final (i, e) in history.indexed)
                  ListRow(
                    leading: RowIcon(
                      i == 0 ? LucideIcons.gauge : LucideIcons.history,
                      color: i == 0 ? RowColors.green : RowColors.graphite,
                    ),
                    title: i == 0
                        ? 'Now, since ${DateFormat('d MMM').format(e.from!)}'
                        : 'From ${DateFormat('d MMM yyyy').format(e.from!)}',
                    subtitle: amounts(e),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}
