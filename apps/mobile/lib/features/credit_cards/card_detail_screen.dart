import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/credit_cards.dart';
import '../../core/money_display.dart';
import '../../core/providers.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/async_view.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/states.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../accounts/account_sheet.dart';
import '../home/account_card.dart';
import '../../shared/sized_skeleton.dart';
import 'credit_cards_screen.dart' show SkeletonPill, sampleCardSummary;
import 'due_labels.dart';

String _money(int paise, bool hidden) => hidden ? '••••' : formatWhole(paise);

/// One credit card: its face, what is owed and when it is due, the limit used and the billing and due days. Change
/// the card (limit, days, digits) from Edit card.
class CardDetailScreen extends ConsumerWidget {
  const CardDetailScreen({super.key, required this.accountId});
  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(creditSummaryProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final card = summary.hasValue
        ? summary.requireValue.cards.where((c) => c.accountId == accountId).firstOrNull
        : null;

    Future<void> refresh() async {
      ref.invalidate(managedAccountsProvider);
      await ref.read(creditSummaryProvider.future).then<void>((_) {}).catchError((_) {});
    }

    final body = AsyncView<CreditSummary>(
      value: summary,
      subject: 'this card',
      onRetry: () => ref.invalidate(managedAccountsProvider),
      loading: const _DetailSkeleton(),
      data: (_) => card == null
          ? EmptyState(
              icon: LucideIcons.creditCard,
              title: 'Card not found',
              message: 'It may have been archived or removed.',
              action: OutlinedButton(
                onPressed: () => context.canPop() ? context.pop() : context.go('/accounts/cards'),
                child: const Text('Back to cards'),
              ),
            )
          : _Loaded(card: card, hidden: hidden),
    );
    return DetailScaffold(
      title: card?.name ?? 'Credit card',
      onRefresh: refresh,
      children: [body, const SizedBox(height: AppSpace.l)],
    );
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.card, required this.hidden});
  final CardSummary card;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(child: _Top(card: card, hidden: hidden)),
        const SizedBox(height: AppSpace.l),
        SizedBox(key: cardDetailDuesKey, child: Entrance(index: 1, child: _Dues(card: card, hidden: hidden))),
        if (!card.configured) ...[
          const SizedBox(height: AppSpace.l),
          Entrance(
            index: 2,
            child: InlineMessage(
              warn: true,
              icon: LucideIcons.calendarX,
              message: 'This card has no due day yet.',
              action: TextButton(
                key: cardDetailAddDueKey,
                onPressed: () => showAccountSheet(context, account: card.account),
                child: const Text('Add a due day'),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpace.l),
        OutlinedButton.icon(
          key: cardDetailEditKey,
          onPressed: () => showAccountSheet(context, account: card.account),
          icon: const Icon(LucideIcons.pencil, size: 16),
          label: const Text('Edit card'),
        ),
      ],
    );
  }
}

/// The card as the real object, the same art as Home and Accounts, with the
/// limit used beside it so the card and its headroom read together.
class _Top extends StatelessWidget {
  const _Top({required this.card, required this.hidden});
  final CardSummary card;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final account = card.account;
    final face = SizedBox(
      width: AccountCard.width,
      height: AccountCard.heightOf(context),
      child: AccountCard(account: account.copyWith(balance: card.balance), hidden: hidden, showBalance: false),
    );
    if (card.creditLimit <= 0) {
      return Align(alignment: Alignment.centerLeft, child: face);
    }
    final ring = ProgressRing(
      value: card.barFill,
      color: ringTone(context, soon: card.hasOwed && (card.daysUntilDue ?? 99) <= 5),
      size: 60,
      stroke: 7,
      semanticLabel: '${card.usedSpoken} of the limit used',
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            card.usedLabel,
            style: t.labelLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ),
    );
    final headroom = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _money(card.available, hidden),
            style: moneyFor(context, MoneySize.row),
          ),
        ),
        Text('available', style: t.bodySmall),
      ],
    );
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    if (big) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          face,
          const SizedBox(height: AppSpace.m),
          Row(
            children: [
              ring,
              const SizedBox(width: AppSpace.m),
              Flexible(child: headroom),
            ],
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        face,
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ring,
              const SizedBox(height: AppSpace.s),
              headroom,
            ],
          ),
        ),
      ],
    );
  }
}

/// Keys of the slots below the top and the dues, the same on the skeleton and the loaded card.
const cardDetailDuesKey = Key('cardDetailDues');
const cardDetailEditKey = Key('cardDetailEdit');
const cardDetailAddDueKey = Key('cardDetailAddDue');
const cardDetailAddLimitKey = Key('cardDetailAddLimit');

/// Loading shaped like the card: the real top (the face, with the ring at large text) and the real dues slab laid out
/// invisibly from a typical card, with bars over them, and the Edit card button's room, in the real gaps.
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sample = sampleCardSummary(context);
    final fact = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 90, child: SkeletonText(style: t.bodySmall, widths: const [1])),
        const SizedBox(height: 2),
        SizedBox(width: 90, child: SkeletonText(style: moneyFor(context, MoneySize.row), widths: const [1])),
      ],
    );
    return SkeletonRegion(
      label: 'Loading card',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedSkeleton(
            sample: _Top(card: sample, hidden: false),
            skeleton: Align(
              alignment: Alignment.topLeft,
              child: SkeletonBox(width: AccountCard.width, height: AccountCard.heightOf(context), radius: AppRadii.xl),
            ),
          ),
          const SizedBox(height: AppSpace.l),
          SizedBox(
            key: cardDetailDuesKey,
            child: SizedSkeleton(
              sample: _Dues(card: sample, hidden: false),
              skeleton: Slab(
                radius: AppRadii.xl,
                padding: const EdgeInsets.fromLTRB(AppSpace.l, AppSpace.l, AppSpace.l, AppSpace.gutter),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SkeletonText(style: t.bodyMedium, widths: const [0.3]),
                    const SizedBox(height: AppSpace.xs),
                    SkeletonText(style: moneyFor(context, MoneySize.display), widths: const [0.5]),
                    const SizedBox(height: AppSpace.s),
                    const Align(alignment: Alignment.centerLeft, child: SkeletonPill()),
                    const SizedBox(height: AppSpace.gutter),
                    const Divider(height: 1),
                    const SizedBox(height: AppSpace.m),
                    Wrap(spacing: AppSpace.l, runSpacing: AppSpace.m, children: [fact, fact]),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.l),
          // The Edit card button, laid out for its height.
          ExcludeSemantics(
            child: Visibility(
              key: cardDetailEditKey,
              visible: false,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(LucideIcons.pencil, size: 16),
                label: const Text('Edit card'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What is owed and by when, how much of the limit is used, the billing day.
class _Dues extends StatelessWidget {
  const _Dues({required this.card, required this.hidden});
  final CardSummary card;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // One figure helper for every card figure (`lib/core/money_display.dart`): a plain amount and what it is.
    final shown = cardBalance(card.balance);
    final soon = card.hasOwed && (card.daysUntilDue ?? 99) <= 5;
    final tone = shown.state != CardFigureState.owed ? c.income : (soon ? c.amber : c.ink);
    final heading = switch (shown.state) {
      CardFigureState.owed => 'Owed now',
      CardFigureState.inCredit => 'In credit',
      CardFigureState.settled => 'Nothing owed',
    };
    final figure = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(heading, style: t.bodyMedium),
        const SizedBox(height: AppSpace.xs),
        HeroFigure(
          text: hidden ? '••••' : shown.amount,
          paise: hidden ? null : card.balance.abs(),
          format: formatWhole,
          style: moneyFor(context, MoneySize.display, color: c.ink),
        ),
        if (card.shared) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            hidden ? 'This card: amount hidden' : 'This card: ${cardBalance(card.ownBalance).text}',
            style: t.bodySmall,
          ),
        ],
        const SizedBox(height: AppSpace.s),
        if (card.configured)
          StatusPill(
            icon: card.hasOwed ? LucideIcons.calendarClock : LucideIcons.circleCheck,
            label: dueLine(card),
            tone: dueTone(card),
          ),
      ],
    );
    final bill = card.billDay;
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.fromLTRB(AppSpace.l, AppSpace.l, AppSpace.l, AppSpace.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          figure,
          const SizedBox(height: AppSpace.gutter),
          Divider(height: 1, color: c.line2),
          const SizedBox(height: AppSpace.m),
          Wrap(
            spacing: AppSpace.l,
            runSpacing: AppSpace.m,
            children: [
              if (card.creditLimit > 0)
                _Fact(label: card.shared ? 'Shared limit' : 'Limit', value: _money(card.creditLimit, hidden))
              else
                _AddFact(
                  key: cardDetailAddLimitKey,
                  label: 'Limit',
                  action: 'Add a limit',
                  onTap: () => showAccountSheet(context, account: card.account),
                ),
              if (card.shared) _Fact(label: 'Shared with', value: card.sharedWith.join(', ')),
              if (bill != null) _Fact(label: card.billTogether ? 'Shared bill day' : 'Bill day', value: 'The ${ordinalDay(bill)}'),
              if (card.dueDay != null) _Fact(label: 'Due day', value: 'The ${ordinalDay(card.dueDay!)}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.bodySmall),
        const SizedBox(height: 2),
        Text(value, style: moneyFor(context, MoneySize.row)),
      ],
    );
  }
}


/// A fact the card does not have yet, as a tappable "Add ..." (never "not set" or "Add it elsewhere" as if it were data).
class _AddFact extends StatelessWidget {
  const _AddFact({super.key, required this.label, required this.action, required this.onTap});
  final String label;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.bodySmall),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
          child: Text(action),
        ),
      ],
    );
  }
}
