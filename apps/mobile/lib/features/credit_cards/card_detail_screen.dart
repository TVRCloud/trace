import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/credit_cards_api.dart';
import '../../core/api/models.dart';
import '../../core/credit_cards.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../home/account_card.dart';
import 'due_labels.dart';
import 'rewards_section.dart';

String _money(int paise, bool hidden) => hidden ? '••••' : formatPaise(paise);

/// One credit card: its face, what to pay and by when, the limit used, the
/// open cycle and the statement for every closed one. Read only.
class CardDetailScreen extends ConsumerWidget {
  const CardDetailScreen({super.key, required this.accountId});
  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(creditSummaryProvider);
    final statements = ref.watch(cardStatementsProvider(accountId));
    final hidden = ref.watch(balanceHiddenProvider);
    final card = summary.hasValue
        ? summary.requireValue.cards
              .where((c) => c.accountId == accountId)
              .firstOrNull
        : null;

    Future<void> refresh() async {
      ref.invalidate(creditSummaryProvider);
      ref.invalidate(cardStatementsProvider(accountId));
      await ref
          .read(cardStatementsProvider(accountId).future)
          .then<void>((_) {})
          .catchError((_) {});
    }

    final Widget body;
    if (card == null &&
        (summary.isLoading || statements.isLoading) &&
        !summary.hasError) {
      body = const _DetailSkeleton();
    } else if (card == null) {
      body = summary.hasError
          ? _Failure(error: summary.error!, onRetry: refresh)
          : const EmptyState(
              icon: LucideIcons.creditCard,
              title: 'Card not found',
              message: 'It may have been archived or removed. Pull back to the list.',
            );
    } else {
      body = _Loaded(
        card: card,
        statements: statements,
        hidden: hidden,
        onRetry: refresh,
      );
    }
    return DetailScaffold(
      title: card?.name ?? 'Credit card',
      onRefresh: refresh,
      children: [
        body,
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({
    required this.card,
    required this.statements,
    required this.hidden,
    required this.onRetry,
  });
  final CardSummary card;
  final AsyncValue<CardStatements> statements;
  final bool hidden;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(
          child: _Top(card: card, hidden: hidden),
        ),
        const SizedBox(height: AppSpace.l),
        Entrance(
          index: 1,
          child: _Dues(
            card: card,
            statements: statements.value,
            hidden: hidden,
          ),
        ),
        const SizedBox(height: AppSpace.l),
        Entrance(
          index: 2,
          child: RewardsSection(
            accountId: card.accountId,
            cardName: card.name,
            hidden: hidden,
          ),
        ),
        const SizedBox(height: AppSpace.l),
        if (!card.configured)
          const Entrance(
            index: 2,
            child: InlineMessage(
              warn: true,
              icon: LucideIcons.calendarX,
              message: "This card has no billing or due day yet, so dues can't be worked out. Set them on the web, then pull down to refresh.",
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, 0, AppSpace.s),
            child: Semantics(
              header: true,
              child: Text('Statements', style: t.titleMedium),
            ),
          ),
          switch (statements) {
            AsyncData(:final value) => Entrance(
              index: 2,
              child: _Statements(data: value, hidden: hidden),
            ),
            AsyncError(:final error) => _Failure(
              error: error,
              onRetry: onRetry,
            ),
            _ => const Column(
              children: [
                Skeleton(height: 64, radius: AppRadii.md),
                SizedBox(height: AppSpace.s),
                Skeleton(height: 64, radius: AppRadii.md),
              ],
            ),
          },
        ],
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
    final account = Account(
      id: card.accountId,
      name: card.name,
      type: 'credit_card',
      balance: -card.balance,
      creditMeta: CreditMeta(
        network: card.network,
        lastFourDigits: card.lastFourDigits,
        creditLimit: card.creditLimit,
      ),
    );
    final face = SizedBox(
      width: AccountCard.width,
      height: AccountCard.heightOf(context),
      child: AccountCard(account: account, hidden: hidden),
    );
    if (card.creditLimit <= 0) {
      return Align(alignment: Alignment.centerLeft, child: face);
    }
    final percent = card.utilization.round();
    final ring = ProgressRing(
      value: card.utilization / 100,
      color: utilTone(context, card.utilization),
      size: 60,
      stroke: 7,
      semanticLabel: '$percent percent of the limit used',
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
    final headroom = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _money(card.available, hidden),
            style: moneyStyle(context, size: 16),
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

/// What to pay and by when, how much of the limit is used, what is unbilled.
class _Dues extends StatelessWidget {
  const _Dues({
    required this.card,
    required this.statements,
    required this.hidden,
  });
  final CardSummary card;
  final CardStatements? statements;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final due = card.payableStatementDue;
    final tone = card.isOverdue
        ? c.expense
        : (card.hasDue && (card.daysUntilDue ?? 99) <= 5 ? c.amber : c.income);
    final minDue = _minimumDue(statements);
    final headline = !card.configured
        ? 'Dues unknown'
        : (due == 0 ? 'Nothing to pay' : 'To pay now');
    final figure = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(headline, style: t.bodyMedium),
        const SizedBox(height: AppSpace.xs),
        HeroFigure(
          text: _money(due, hidden),
          paise: hidden ? null : due,
          format: formatPaise,
          style: displayMoney(
            context,
            size: 34,
            color: card.isOverdue ? c.expense : c.ink,
          ),
        ),
        const SizedBox(height: AppSpace.s),
        if (card.configured && due > 0) ...[
          StatusPill(
            icon: card.isOverdue
                ? LucideIcons.circleAlert
                : LucideIcons.calendarClock,
            label: dueLine(card),
            tone: dueTone(
              days: card.daysUntilDue,
              overdue: card.isOverdue,
              hasDue: true,
            ),
          ),
          if (minDue != null && minDue > 0)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s),
              child: Text(
                'Minimum ${_money(minDue, hidden)}',
                style: t.bodySmall,
              ),
            ),
        ] else if (card.configured)
          Text(
            '${_money(card.unbilledUsage, hidden)} spent, not billed yet',
            style: t.bodySmall,
          ),
      ],
    );
    return Slab(
      tint: card.configured ? tone : null,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          figure,
          const SizedBox(height: AppSpace.l - 4),
          Divider(height: 1, color: c.line2),
          const SizedBox(height: AppSpace.m),
          Wrap(
            spacing: AppSpace.l,
            runSpacing: AppSpace.m,
            children: [
              _Fact(
                label: 'Not billed yet',
                value: _money(card.unbilledUsage, hidden),
              ),
              _Fact(
                label: 'Limit',
                value: card.creditLimit > 0
                    ? _money(card.creditLimit, hidden)
                    : 'No limit set',
              ),
            ],
          ),
          if (statements?.cycle case final cycle?) ...[
            const SizedBox(height: AppSpace.m),
            Text(
              'Open cycle ${shortDay(cycle.periodStart)} to ${shortDay(cycle.periodEnd)}',
              style: t.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// The smallest payment of the next unpaid statement, when the server sent statements.
int? _minimumDue(CardStatements? s) {
  if (s == null) return null;
  final unpaid = s.statements.where((x) => x.remainingDue > 0).toList()
    ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  return unpaid.isEmpty ? null : unpaid.first.minPayment;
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
        Text(value, style: moneyStyle(context, size: 16)),
      ],
    );
  }
}

class _Statements extends StatelessWidget {
  const _Statements({required this.data, required this.hidden});
  final CardStatements data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (data.statements.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpace.l,
          horizontal: AppSpace.xs,
        ),
        child: Text(
          data.message ?? 'Statements appear here after the first full billing cycle with spending.',
          style: t.bodyMedium,
        ),
      );
    }
    return Slab(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Column(
        children: [
          for (final (i, s) in data.statements.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: AppSpace.gutter,
                endIndent: AppSpace.gutter,
                color: context.colors.line2,
              ),
            StatementRow(statement: s, hidden: hidden),
          ],
        ],
      ),
    );
  }
}

/// One closed cycle: its month, the state, what it came to and what is left.
class StatementRow extends StatelessWidget {
  const StatementRow({
    super.key,
    required this.statement,
    required this.hidden,
  });
  final Statement statement;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final s = statement;
    final (icon, label, tone) = switch (s.state) {
      StatementState.paid => (LucideIcons.circleCheck, 'Paid', PillTone.good),
      StatementState.overdue => (
        LucideIcons.circleAlert,
        'Overdue',
        PillTone.bad,
      ),
      StatementState.due => (
        LucideIcons.calendarClock,
        'Due ${shortDay(s.dueDate)}',
        PillTone.warn,
      ),
      StatementState.closed => (
        LucideIcons.calendarClock,
        'Due ${shortDay(s.dueDate)}',
        PillTone.neutral,
      ),
    };
    final partly = s.paidAmount > 0 && s.remainingDue > 0;
    final title = shortMonth(s.periodEnd);
    final shown = s.state == StatementState.paid
        ? s.statementBalance
        : s.remainingDue;
    final spoken =
        '$title statement, $label, ${hidden ? 'amount hidden' : '${spokenPaise(shown)}${s.state == StatementState.paid ? ' paid' : ' left to pay'}'}';
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: t.titleSmall),
        Text(
          '${shortDay(s.periodStart)} to ${shortDay(s.periodEnd)}',
          style: t.bodySmall,
        ),
      ],
    );
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final amount = Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          _money(shown, hidden),
          style: moneyStyle(
            context,
            size: 16,
            color: s.state == StatementState.overdue ? c.expense : c.ink,
          ),
        ),
        if (s.state != StatementState.paid && s.minPayment > 0)
          Text('Min ${_money(s.minPayment, hidden)}', style: t.bodySmall),
      ],
    );
    return Semantics(
      container: true,
      label: spoken,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.gutter,
            vertical: AppSpace.m,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (MediaQuery.textScalerOf(context).scale(1) > 1.3)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [heading, const SizedBox(height: 2), amount],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: AppSpace.m),
                    amount,
                  ],
                ),
              const SizedBox(height: AppSpace.s),
              StatusPill(icon: icon, label: label, tone: tone),
              if (partly) ...[
                const SizedBox(height: AppSpace.s),
                GlowBar(value: s.paidShare, color: c.income, height: 6),
                const SizedBox(height: 4),
                Text(
                  '${_money(s.paidAmount, hidden)} paid of ${_money(s.statementBalance, hidden)}',
                  style: t.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Skeleton(height: 190, radius: AppRadii.lg),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 210, radius: AppRadii.xl),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 64, radius: AppRadii.md),
      ],
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure({required this.error, required this.onRetry});
  final Object error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't show card statements to the app yet. Update the server, then pull down to try again.",
        action: TextButton(onPressed: onRetry, child: const Text('Try again')),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? (error as ApiException).plainMessage
          : "Couldn't load this card.",
      onRetry: onRetry,
    );
  }
}
