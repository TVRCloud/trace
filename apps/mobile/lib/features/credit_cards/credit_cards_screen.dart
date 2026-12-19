import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/credit_cards.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/providers.dart';
import '../../shared/motion.dart';
import '../../shared/scale.dart';
import '../../shared/premium.dart';
import '../../shared/async_view.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/pills.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../core/api/models.dart';
import '../../core/dates.dart' show zonedNowOf;
import '../accounts/account_sheet.dart';
import '../../shared/sized_skeleton.dart';
import 'due_labels.dart';

/// Keys of what sits below the hero and the first card, the same on the skeleton and the loaded list
/// (`test/no_shift_money_test.dart`).
const cardsHeroGapKey = Key('cardsHeroGap');
const cardsSecondTileKey = Key('cardsSecondTile');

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
        // Value first: editing an account invalidates the accounts, and the cards stay on screen while they reload.
        AsyncView<CreditSummary>(
          value: summary,
          subject: 'your cards',
          loading: const CardsSkeleton(),
          onRetry: () => ref.invalidate(managedAccountsProvider),
          data: (value) => value.cards.isEmpty ? const _Empty() : _Loaded(summary: value, hidden: hidden),
        ),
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
        const SizedBox(key: cardsHeroGapKey, height: AppSpace.m),
        for (final (i, c) in cards.indexed)
          Padding(
            key: i == 1 ? cardsSecondTileKey : null,
            padding: const EdgeInsets.only(bottom: AppSpace.m),
            child: Entrance(
              index: i + 1,
              child: CardTile(
                card: c,
                hidden: hidden,
                onTap: () => context.push('/accounts/cards/${c.accountId}'),
              ),
            ),
          ),
      ],
    );
  }
}

String _money(int paise, bool hidden) => hidden ? '••••' : formatWhole(paise);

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
    final tone = due == 0 ? c.income : (soon ? c.amber : c.ink);
    final label = due == 0 ? 'Nothing owed right now' : 'Owed on your cards';
    final detail = next != null ? '${next.name}: ${dueLine(next).toLowerCase()}' : 'Paid up';
    final ring = ProgressRing(
      value: summary.used,
      color: ringTone(context, soon: soon),
      size: 76,
      stroke: 8,
      semanticLabel: '${summary.usedSpoken} of your total limit used',
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            summary.usedLabel,
            style: t.labelLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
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
          format: formatWhole,
          style: moneyFor(context, MoneySize.display,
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
      padding: const EdgeInsets.fromLTRB(AppSpace.l, AppSpace.l, AppSpace.l, AppSpace.gutter),
      semanticLabel:
          '$label, ${hidden ? 'hidden' : spokenPaise(due)}. $detail. ${summary.usedSpoken} of limit used',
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
    final owed = hidden ? 'amount hidden' : spokenCardBalance(card.balance);
    final limit = card.creditLimit > 0
        ? ', ${card.usedSpoken} of the limit used, ${utilWords(card.utilization)}'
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
    final pct = card.utilization;
    final limitLine = card.creditLimit > 0
        ? '${card.usedLabel} of ${_money(card.creditLimit, hidden)} used${card.shared ? ' across ${card.sharedWith.length + 1} cards' : ''} · '
            '${utilWords(pct)} · ${_money(card.available, hidden)} available'
        : 'No limit yet. Open the card to add one.';
    // The band is said in words (and a glyph at the top band), never by the bar's colour alone.
    final limitText = Text.rich(
      TextSpan(
        children: [
          if (card.creditLimit > 0 && utilHigh(pct))
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(LucideIcons.triangleAlert, size: scaledIconSize(context, 14), color: context.colors.amberText),
              ),
            ),
          TextSpan(text: limitLine),
        ],
      ),
      style: t.bodySmall,
    );
    final figure = cardBalance(card.balance);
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
                Text(hidden ? '••••' : figure.amount, style: moneyFor(context, MoneySize.large)),
                if (!hidden && figure.note != null) Text(figure.note!, style: t.bodySmall),
                pill,
              ],
            ),
            if (card.creditLimit > 0) ...[
              const SizedBox(height: AppSpace.m),
              GlowBar(value: card.barFill, color: tone),
            ],
            const SizedBox(height: AppSpace.s),
            limitText,
            if (card.shared) Text('Shares its limit and what is owed with ${card.sharedWith.join(', ')}', style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// A [StatusPill] as a bar: the real pill is laid out (not drawn) for its size, a pill-shaped block is drawn over it.
class SkeletonPill extends StatelessWidget {
  const SkeletonPill({super.key});

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ExcludeSemantics(
        child: Visibility(
          visible: false,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: const StatusPill(icon: LucideIcons.calendarClock, label: 'Due in 10 days, the 25th'),
        ),
      ),
      const Positioned.fill(child: SkeletonBox(height: 0, radius: AppRadii.pill)),
    ],
  );
}

/// A typical card, to size skeletons (never shown): a visa with a limit, something owed, billed on the 5th, due on the 25th.
/// [wide] uses wide digits (the hero's "available of" line sits near the edge of its column at 1x, and a real total can be wider).
CardSummary sampleCardSummary(BuildContext context, {bool wide = false}) {
  final now = zonedNowOf(context);
  return CardSummary(
    account: Account(
      id: 'sample',
      name: 'ICICI Credit Card',
      type: 'credit_card',
      balance: wide ? -2200000 : -450000,
      card: CardDetails(network: 'visa', lastFour: '4242', creditLimit: wide ? 90000000 : 15000000, billDay: 5, dueDay: 25),
    ),
    today: DateTime(now.year, now.month, now.day),
  );
}

/// The loading state shaped like the list: the real hero and two real card tiles, laid out invisibly from a typical
/// card (so every line wraps as it will at the text size), with bars drawn over them, in the real gaps, so the cards
/// land where these were.
class CardsSkeleton extends StatelessWidget {
  const CardsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sample = sampleCardSummary(context);
    final ring = const SkeletonBox(height: 76, circle: true);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonText(style: t.bodyMedium, widths: const [0.5]),
        const SizedBox(height: AppSpace.xs),
        SkeletonText(style: moneyFor(context, MoneySize.display), widths: const [0.6]),
        const SizedBox(height: AppSpace.s),
        SkeletonText(style: t.bodySmall, widths: const [1, 0.5]),
      ],
    );
    Widget tile(int i) => Padding(
      key: i == 1 ? cardsSecondTileKey : null,
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: SizedSkeleton(
        sample: CardTile(card: sample, hidden: false, onTap: () {}),
        skeleton: Slab(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SkeletonBox(width: 52, height: 52 * 0.64, radius: 7),
                  const SizedBox(width: AppSpace.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonText(style: t.titleMedium, widths: const [0.5]),
                        SkeletonText(style: t.bodySmall, widths: const [0.3]),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.m),
              SizedBox(width: 110, child: SkeletonText(style: moneyFor(context, MoneySize.large), widths: const [1])),
              const SizedBox(height: AppSpace.m),
              const SkeletonBox(height: 8, radius: 4),
              const SizedBox(height: AppSpace.s),
              SkeletonText(style: t.bodySmall, widths: const [0.85]),
            ],
          ),
        ),
      ),
    );
    return SkeletonRegion(
      label: 'Loading cards',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedSkeleton(
            sample: CardsHero(summary: CreditSummary([sampleCardSummary(context, wide: true)]), hidden: false),
            skeleton: Slab(
              radius: AppRadii.xl,
              padding: const EdgeInsets.fromLTRB(AppSpace.l, AppSpace.l, AppSpace.l, AppSpace.gutter),
              child: _big(context)
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [ring, const SizedBox(height: AppSpace.m), text],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [Expanded(child: text), const SizedBox(width: AppSpace.m), ring],
                    ),
            ),
          ),
          const SizedBox(key: cardsHeroGapKey, height: AppSpace.m),
          tile(0),
          tile(1),
        ],
      ),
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

