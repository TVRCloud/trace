import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/api/api_error.dart';
import '../../core/credit_cards.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../accounts/account_sheet.dart';
import 'due_labels.dart';

/// Plan > Credit cards: what is owed across every card, then one tile per card with its due day and how much of
/// the limit is used. Everything comes from the card accounts (limit, billing and due day); add or change a card
/// from here or from Accounts.
class CreditCardsScreen extends ConsumerWidget {
  const CreditCardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(creditSummaryProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    return DetailScaffold(
      title: 'Credit cards',
      onRefresh: () async {
        ref.invalidate(managedAccountsProvider);
        await ref.read(creditSummaryProvider.future).then<void>((_) {}).catchError((_) {});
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

class _Loaded extends StatelessWidget {
  const _Loaded({required this.summary, required this.hidden});
  final CreditSummary summary;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    // Soonest due day first among cards that owe something, then the rest by what they owe.
    final cards = [...summary.cards]
      ..sort((a, b) {
        if (a.hasOwed != b.hasOwed) return a.hasOwed ? -1 : 1;
        final ad = a.nextDueDate, bd = b.nextDueDate;
        if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
        return b.owed.compareTo(a.owed);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(child: CardsHero(summary: summary, hidden: hidden)),
        const SizedBox(height: AppSpace.l),
        for (final (i, c) in cards.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.m),
            child: Entrance(
              index: i + 1,
              child: CardTile(
                card: c,
                hidden: hidden,
                onTap: () => context.push('/plan/credit-cards/${c.accountId}'),
              ),
            ),
          ),
      ],
    );
  }
}

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// Past this text scale rows that sit side by side stack instead.
bool _big(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// What is owed across all cards, the one loud thing on the page: the figure counts up, the ring says how much of
/// every limit is in use.
class CardsHero extends StatelessWidget {
  const CardsHero({super.key, required this.summary, required this.hidden});
  final CreditSummary summary;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final due = summary.totalOwed;
    final next = summary.nextDue;
    final soon = next != null && (next.daysUntilDue ?? 99) <= 5;
    final tone = due == 0 ? c.income : (soon ? c.amber : c.hero);
    final label = due == 0 ? 'Nothing owed right now' : 'Owed on your cards';
    final detail = next != null ? '${next.name}: ${dueLine(next).toLowerCase()}' : 'Paid up';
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
            color: c.ink,
          ),
        ),
        const SizedBox(height: AppSpace.s),
        Text(detail, style: t.bodySmall),
        if (summary.totalLimit > 0) ...[
          const SizedBox(height: 2),
          Text(
            '${_money(summary.totalAvailable, hidden)} available of ${_money(summary.totalLimit, hidden)}',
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
  });
  final CardSummary card;
  final bool hidden;
  final VoidCallback onTap;

  String get _spoken {
    final owed = hidden ? 'amount hidden' : '${spokenPaise(card.owed)} owed';
    final limit = card.creditLimit > 0
        ? ', ${card.utilization.round()} percent of the limit used'
        : '';
    final last = card.lastFour == null ? '' : ' ending ${card.lastFour}';
    return '${card.name}$last, $owed, ${dueLine(card)}$limit';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tone = utilTone(context, card.utilization);
    final pill = StatusPill(
      icon: card.hasOwed ? LucideIcons.calendarClock : LucideIcons.circleCheck,
      label: dueLine(card),
      tone: dueTone(card),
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
              if (card.lastFour != null)
                Text(
                  hidden ? '•••• ••••' : '•••• ${card.lastFour}',
                  style: t.bodySmall,
                ),
            ],
          ),
        ),
        const Icon(LucideIcons.chevronRight, size: 18),
      ],
    );
    final limitLine = card.creditLimit > 0
        ? '${card.utilization.round()}% of ${_money(card.creditLimit, hidden)} used${card.shared ? ' across ${card.sharedWith.length + 1} cards' : ''} · ${_money(card.available, hidden)} available'
        : 'No credit limit set';
    return Slab(
      onTap: onTap,
            semanticLabel: _spoken,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            head,
            const SizedBox(height: AppSpace.m),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.m,
              runSpacing: AppSpace.s,
              children: [
                Text(_money(card.owed, hidden), style: displayMoney(context, size: 26)),
                Text('owed', style: t.bodySmall),
                pill,
              ],
            ),
            if (card.creditLimit > 0) ...[
              const SizedBox(height: AppSpace.m),
              GlowBar(value: (card.utilization / 100).clamp(0.0, 1.0), color: tone),
            ],
            const SizedBox(height: AppSpace.s),
            Text(limitLine, style: t.bodySmall),
            if (card.shared) Text('Shares its limit with ${card.sharedWith.join(', ')}', style: t.bodySmall),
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
              'Add an account of type credit card, with its limit and its billing and due days, and it shows up here.',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.m),
            FilledButton(
              onPressed: () => showAccountSheet(context, type: 'credit_card'),
              child: const Text('Add a card'),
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
    return ErrorState(
      message: error is ApiException ? (error as ApiException).plainMessage : "Couldn't load your cards.",
      onRetry: () => ref.invalidate(managedAccountsProvider),
    );
  }
}
