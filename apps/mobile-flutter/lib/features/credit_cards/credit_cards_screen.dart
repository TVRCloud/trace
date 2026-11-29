import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/credit_cards_api.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/rewards_api.dart';
import '../../core/credit_cards.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/rewards.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'due_labels.dart';
import 'reward_labels.dart';

/// Plan > Credit cards: what is due across every card, then one tile per
/// card with its dues and how much of the limit is used. Read only: paying a
/// card and reminders come with bill reminders later.
class CreditCardsScreen extends ConsumerWidget {
  const CreditCardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(creditSummaryProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    return DetailScaffold(
      title: 'Credit cards',
      onRefresh: () async {
        ref.invalidate(creditSummaryProvider);
        ref.invalidate(rewardsOverviewProvider);
        await ref
            .read(creditSummaryProvider.future)
            .then<void>((_) {})
            .catchError((_) {});
      },
      children: [
        switch (summary) {
          AsyncData(:final value) when value.cards.isEmpty => const _Empty(),
          AsyncData(:final value) => _Loaded(summary: value, hidden: hidden),
          AsyncError(:final error) => _Failure(error: error),
          _ => const CardsSkeleton(),
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

class _Loaded extends ConsumerWidget {
  const _Loaded({required this.summary, required this.hidden});
  final CreditSummary summary;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A hint only: when the server cannot answer, the list simply has none.
    final rewards = ref.watch(rewardsOverviewProvider).value;
    final byCard = {
      for (final r in rewards?.cards ?? const <CardRewards>[])
        if (r.rule != null) r.accountId: r,
    };
    // Most urgent first: overdue, then the soonest due date, then the rest by balance.
    final cards = [...summary.cards]
      ..sort((a, b) {
        if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
        if (a.hasDue != b.hasDue) return a.hasDue ? -1 : 1;
        final ad = a.nextDueDate, bd = b.nextDueDate;
        if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
        return b.balance.compareTo(a.balance);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(
          child: CardsHero(summary: summary, hidden: hidden),
        ),
        if (rewards != null && byCard.isNotEmpty) ...[
          const SizedBox(height: AppSpace.m),
          Entrance(
            index: 1,
            child: _RewardsRow(overview: rewards, hidden: hidden),
          ),
        ],
        const SizedBox(height: AppSpace.l),
        for (final (i, c) in cards.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.m),
            child: Entrance(
              index: i + 1,
              child: CardTile(
                card: c,
                hidden: hidden,
                rewardsLine: _rewardsLine(byCard[c.accountId], hidden),
                onTap: () => context.push('/plan/credit-cards/${c.accountId}'),
              ),
            ),
          ),
      ],
    );
  }
}

/// "Earned ₹212.00 this cycle", or the rule when there is no estimate yet.
String? _rewardsLine(CardRewards? r, bool hidden) {
  if (r == null || r.rule == null) return null;
  final cycle = r.current;
  if (r.hasEstimate && cycle != null) {
    return 'Earned ${earnedWords(cycle, hidden: hidden)} this cycle';
  }
  return 'Earns ${ruleSummary(r.rule!)}';
}

/// What the cards with rewards are earning this cycle, in one quiet row under
/// the dues so the page still leads with what is owed.
class _RewardsRow extends StatelessWidget {
  const _RewardsRow({required this.overview, required this.hidden});
  final RewardsOverview overview;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final n = overview.withRules;
    final spoken = hidden
        ? 'Rewards this cycle, amount hidden'
        : 'Rewards this cycle, ${spokenPaise(overview.currentValue)} across $n ${n == 1 ? 'card' : 'cards'}';
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: Slab(
        tint: RowColors.yellow,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.gutter,
          vertical: AppSpace.m,
        ),
        child: Row(
          children: [
            const TileIcon(LucideIcons.gift, size: 36),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Rewards this cycle', style: t.titleSmall),
                  Text(
                    'across $n ${n == 1 ? 'card' : 'cards'}',
                    style: t.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.s),
            hidden
                ? Text('••••', style: moneyStyle(context, size: 20))
                : AnimatedMoney(
                    paise: overview.currentValue,
                    style: moneyStyle(context, size: 20),
                    format: formatRupees,
                  ),
          ],
        ),
      ),
    );
  }
}

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// Past this text scale rows that sit side by side stack instead.
bool _big(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// What is due now across all cards, the one loud thing on the page: the
/// figure counts up, the ring says how much of every limit is in use.
class CardsHero extends StatelessWidget {
  const CardsHero({super.key, required this.summary, required this.hidden});
  final CreditSummary summary;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final due = summary.totalPayableStatementDue;
    final next = summary.nextDue;
    final overdue = summary.anyOverdue;
    final soon = !overdue && next != null && (next.daysUntilDue ?? 99) <= 5;
    final tone = due == 0
        ? c.income
        : (overdue ? c.expense : (soon ? c.amber : c.hero));
    final label = due == 0 ? 'Nothing due right now' : 'Due on your cards';
    final detail = next != null
        ? '${next.name}: ${dueLine(next).toLowerCase()}'
        : '${_money(summary.totalUnbilledUsage, hidden)} spent, not billed yet';
    final percent = (summary.used * 100).round();
    final ring = ProgressRing(
      value: summary.used,
      color: utilTone(context, summary.used * 100),
      size: 76,
      stroke: 8,
      semanticLabel: '$percent percent of your total limit used',
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$percent%',
            style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodyMedium),
        const SizedBox(height: AppSpace.xs),
        HeroFigure(
          text: _money(due, hidden),
          paise: hidden ? null : due,
          format: formatRupees,
          style: displayMoney(
            context,
            size: 40,
            color: overdue ? c.expense : c.ink,
          ),
        ),
        const SizedBox(height: AppSpace.s),
        Text(detail, style: t.bodySmall),
        if (summary.totalLimit > 0) ...[
          const SizedBox(height: 2),
          Text(
            '${_money(summary.totalAvailableCredit, hidden)} available of ${_money(summary.totalLimit, hidden)}',
            style: t.bodySmall,
          ),
        ],
      ],
    );
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      semanticLabel:
          '$label, ${hidden ? 'hidden' : spokenPaise(due)}. $detail. $percent percent of limit used',
      child: _big(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ring,
                const SizedBox(height: AppSpace.m),
                text,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: text),
                const SizedBox(width: AppSpace.m),
                ring,
              ],
            ),
    );
  }
}

/// A small drawn card: the network's metal and a chip.
class MiniCard extends StatelessWidget {
  const MiniCard({super.key, required this.network, this.width = 52});
  final String? network;
  final double width;

  @override
  Widget build(BuildContext context) {
    final colors =
        AppGradients.network(network) ?? AppGradients.account('credit_card');
    final h = width * 0.64;
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: h,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * 0.14),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: Align(
          alignment: const Alignment(-0.62, -0.25),
          child: Container(
            width: width * 0.24,
            height: width * 0.18,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(width * 0.04),
              gradient: const LinearGradient(
                colors: [CardArt.chipLight, CardArt.chipDeep],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One card: its face, what is owed, when it is due and the limit used.
class CardTile extends StatelessWidget {
  const CardTile({
    super.key,
    required this.card,
    required this.hidden,
    required this.onTap,
    this.rewardsLine,
  });
  final CardSummary card;
  final bool hidden;
  final VoidCallback onTap;

  /// "Earned ₹212 this cycle", shown when the card has a rewards rule.
  final String? rewardsLine;

  String get _spoken {
    final owed = hidden ? 'amount hidden' : '${spokenPaise(card.balance)} owed';
    final limit = card.creditLimit > 0
        ? ', ${card.utilization.round()} percent of the limit used'
        : '';
    final last = card.lastFourDigits == null
        ? ''
        : ' ending ${card.lastFourDigits}';
    final rewards = rewardsLine == null ? '' : ', $rewardsLine';
    return '${card.name}$last, $owed, ${dueLine(card)}$limit$rewards';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final tone = utilTone(context, card.utilization);
    final pill = StatusPill(
      icon: card.isOverdue
          ? LucideIcons.circleAlert
          : (card.hasDue ? LucideIcons.calendarClock : LucideIcons.circleCheck),
      label: dueLine(card),
      tone: card.configured
          ? dueTone(
              days: card.daysUntilDue,
              overdue: card.isOverdue,
              hasDue: card.hasDue,
            )
          : PillTone.neutral,
    );
    final head = Row(
      children: [
        MiniCard(network: card.network),
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                card.name,
                style: t.titleMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (card.lastFourDigits != null)
                Text(
                  hidden ? '•••• ••••' : '•••• ${card.lastFourDigits}',
                  style: t.bodySmall,
                ),
            ],
          ),
        ),
        const Icon(LucideIcons.chevronRight, size: 18),
      ],
    );
    final limitLine = card.creditLimit > 0
        ? '${card.utilization.round()}% of ${_money(card.creditLimit, hidden)} used · ${_money(card.available, hidden)} available'
        : 'No credit limit set';
    return Slab(
      onTap: onTap,
      tint: card.isOverdue ? c.expense : null,
      semanticLabel: _spoken,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            head,
            const SizedBox(height: AppSpace.m),
            if (card.configured)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.m,
                runSpacing: AppSpace.s,
                children: [
                  Text(
                    _money(card.balance, hidden),
                    style: displayMoney(context, size: 26),
                  ),
                  Text('owed', style: t.bodySmall),
                  pill,
                ],
              )
            else ...[
              pill,
              const SizedBox(height: AppSpace.s),
              Text(
                'Set the billing and due day for this card on the web to see what is owed.',
                style: t.bodySmall,
              ),
            ],
            if (card.configured && card.creditLimit > 0) ...[
              const SizedBox(height: AppSpace.m),
              GlowBar(value: card.utilization / 100, color: tone),
            ],
            if (card.configured) ...[
              const SizedBox(height: AppSpace.s),
              Text(limitLine, style: t.bodySmall),
            ],
            if (rewardsLine != null) ...[
              const SizedBox(height: AppSpace.s),
              Row(
                children: [
                  const Icon(LucideIcons.gift, size: 14),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(child: Text(rewardsLine!, style: t.bodySmall)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class CardsSkeleton extends StatelessWidget {
  const CardsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Skeleton(height: 148, radius: AppRadii.xl),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 150, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 150, radius: AppRadii.lg),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Entrance(
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.xl),
        child: Column(
          children: [
            const Opacity(
              opacity: 0.9,
              child: MiniCard(network: null, width: 120),
            ),
            const SizedBox(height: AppSpace.l),
            Text(
              'No credit cards yet',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Add an account of type credit card, with its billing and due days, and its dues and statements show up here.',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.m),
            OutlinedButton(
              onPressed: () => context.go('/accounts'),
              child: const Text('Open accounts'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Failure extends ConsumerWidget {
  const _Failure({required this.error});
  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't show credit card dues to the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(creditSummaryProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? (error as ApiException).plainMessage
          : "Couldn't load your cards.",
      onRetry: () => ref.invalidate(creditSummaryProvider),
    );
  }
}
