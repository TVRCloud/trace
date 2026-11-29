import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show Budget, BudgetLevel, isOldServer;
import '../../core/api/household_api.dart';
import '../../core/category_style.dart';
import '../../core/household.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../budgets/budget_look.dart';
import 'add_shared_sheet.dart';
import 'household_look.dart';

/// One household shared with you: the balance, the accounts, the recent rows, budgets when the owner included them,
/// and (for an editor) a way to add income or an expense. Everything is in the owner's currency.
class SharedHouseholdScreen extends ConsumerStatefulWidget {
  const SharedHouseholdScreen({super.key, required this.ownerId});
  final String ownerId;

  @override
  ConsumerState<SharedHouseholdScreen> createState() =>
      _SharedHouseholdScreenState();
}

class _SharedHouseholdScreenState extends ConsumerState<SharedHouseholdScreen> {
  bool _moreBusy = false;

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _refresh() async {
    ref.invalidate(sharedAccountsProvider(widget.ownerId));
    ref.invalidate(sharedSummaryProvider(widget.ownerId));
    ref.invalidate(sharedBudgetsProvider(widget.ownerId));
    await Future.wait([
      ref.read(sharedLedgerProvider(widget.ownerId).notifier).refresh(),
      ref.read(householdProvider.notifier).refresh(),
      ref
          .read(sharedAccountsProvider(widget.ownerId).future)
          .then<void>((_) {})
          .catchError((_) {}),
    ]);
  }

  Future<void> _more() async {
    if (_moreBusy) return;
    setState(() => _moreBusy = true);
    try {
      await ref.read(sharedLedgerProvider(widget.ownerId).notifier).more();
    } catch (e) {
      _said(householdMessage(e));
    } finally {
      if (mounted) setState(() => _moreBusy = false);
    }
  }

  Future<void> _add(SharedAccounts data) async {
    Haptics.select();
    final saved = await showAddSharedSheet(
      context,
      ownerId: widget.ownerId,
      data: data,
    );
    if (saved != null) _said('Added');
  }

  Future<void> _leave(HouseholdShare share, String ownerName) async {
    final ok = await confirmDestructive(
      context,
      title: 'Leave $ownerName\'s household?',
      body: 'You stop seeing their shared accounts. They can invite you again.',
      action: 'Leave',
    );
    if (!ok || !mounted) return;
    try {
      await ref
          .read(actionKeysProvider)
          .run(
            'leave:${share.id}',
            (key) =>
                ref.read(householdProvider.notifier).remove(share, key: key),
          );
      if (!mounted) return;
      Navigator.of(context).maybePop();
    } catch (e) {
      _said(householdMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(sharedAccountsProvider(widget.ownerId));
    final hidden = ref.watch(balanceHiddenProvider);
    final data = accounts.value;
    final shares = ref.watch(householdProvider).value;
    final share = shares?.households
        .where((s) => s.owner.id == widget.ownerId)
        .firstOrNull;
    final name = data?.owner.name ?? share?.owner.name ?? 'Household';
    return DetailScaffold(
      showAlertsBell: false,
      title: name,
      actions: [
        if (data != null && data.canAdd)
          RoundIconButton(
            tooltip: 'Add a transaction',
            icon: LucideIcons.plus,
            onPressed: () => _add(data),
          ),
      ],
      onRefresh: _refresh,
      children: [
        // A reload keeps the old figures on screen: the skeleton is only for the first load.
        ...switch (accounts) {
          _ when data != null => _body(data, hidden, share, name),
          AsyncError(:final error) => [_errorView(error)],
          _ => const [SkeletonRows(count: 4)],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _body(
    SharedAccounts data,
    bool hidden,
    HouseholdShare? share,
    String name,
  ) {
    final t = Theme.of(context).textTheme;
    final summary = ref.watch(sharedSummaryProvider(widget.ownerId));
    final ledger = ref.watch(sharedLedgerProvider(widget.ownerId));
    return [
      Entrance(
        child: SharedHero(data: data, summary: summary, hidden: hidden),
      ),
      const SizedBox(height: AppSpace.l),
      Entrance(
        index: 1,
        child: GroupedSection(
          header: 'Accounts',
          dividerIndent: ListRow.textInset,
          footer: data.accounts.isEmpty
              ? 'Nothing is shared with you right now.'
              : null,
          children: [
            for (final a in data.accounts)
              ListRow(
                key: ValueKey('shared-account-${a.id}'),
                leading: RowIcon(accountIcon(a.type), color: RowColors.blue),
                title: a.name,
                value: sharedMoney(a.balance, data.currency, hidden: hidden),
                semanticsLabel:
                    '${a.name}, ${sharedSpoken(a.balance, data.currency, hidden: hidden)}',
              ),
          ],
        ),
      ),
      if (data.includeBudgets) ...[
        const SizedBox(height: AppSpace.s),
        SharedBudgets(
          ownerId: widget.ownerId,
          currency: data.currency,
          hidden: hidden,
        ),
      ],
      const SizedBox(height: AppSpace.s),
      Entrance(
        index: 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                AppSpace.l,
                AppSpace.gutter,
                AppSpace.s,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  'RECENT',
                  style: t.labelSmall?.copyWith(letterSpacing: 0.6),
                ),
              ),
            ),
            ...switch (ledger) {
              AsyncData(:final value) when value.rows.isEmpty => [
                const EmptyState(
                  icon: LucideIcons.receipt,
                  title: 'No transactions yet',
                ),
              ],
              AsyncData(:final value) => [
                Card(
                  child: Column(
                    children: [
                      for (final (i, r) in value.rows.indexed) ...[
                        if (i > 0) const Divider(indent: ListRow.textInset),
                        SharedTxnRow(
                          row: r,
                          accountName: data.nameOf(r.account),
                          transferName: data.nameOf(r.transferTo),
                          currency: data.currency,
                          hidden: hidden,
                        ),
                      ],
                    ],
                  ),
                ),
                if (value.hasMore)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s),
                    child: Center(
                      child: TextButton(
                        key: const ValueKey('more-rows'),
                        onPressed: _moreBusy ? null : _more,
                        child: Text(_moreBusy ? 'Loading' : 'Show more'),
                      ),
                    ),
                  ),
              ],
              AsyncError(:final error) => [
                InlineMessage(
                  warn: true,
                  icon: Icons.error_outline_rounded,
                  message: householdMessage(error),
                  action: TextButton(
                    onPressed: () =>
                        ref.invalidate(sharedLedgerProvider(widget.ownerId)),
                    child: const Text('Try again'),
                  ),
                ),
              ],
              _ => [const SkeletonRows(count: 3)],
            },
          ],
        ),
      ),
      if (share != null) ...[
        const SizedBox(height: AppSpace.m),
        GroupedSection(
          children: [
            ListRow(
              title: 'Leave this household',
              destructive: true,
              onTap: () => _leave(share, name),
            ),
          ],
        ),
      ],
    ];
  }

  Widget _errorView(Object error) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't share households yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () =>
              ref.invalidate(sharedAccountsProvider(widget.ownerId)),
          child: const Text('Try again'),
        ),
      );
    }
    // 404 is the same for a revoked share, a stranger and a typo: one neutral line, nothing to retry.
    if (error is ApiException && error.code == 'NOT_FOUND') {
      return EmptyState(
        icon: LucideIcons.lock,
        title: 'Not available',
        message: householdMessage(error),
        action: OutlinedButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Back'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.plainMessage
          : "Couldn't load this household.",
      onRetry: () => ref.invalidate(sharedAccountsProvider(widget.ownerId)),
    );
  }
}

/// The balance of what is shared, with this month's income and spending under it.
class SharedHero extends StatelessWidget {
  const SharedHero({
    super.key,
    required this.data,
    required this.summary,
    required this.hidden,
  });
  final SharedAccounts data;
  final AsyncValue<SharedSummary> summary;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final s = summary.value;
    final total =
        s?.balance ?? data.accounts.fold<int>(0, (sum, a) => sum + a.balance);
    String money(int v) => sharedMoney(v, data.currency, hidden: hidden);
    Widget flow(String label, int? v, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.bodySmall),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              v == null ? '—' : money(v),
              style: moneyStyle(context, size: 17, color: color),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      label:
          'Shared balance ${sharedSpoken(total, data.currency, hidden: hidden)}'
          '${s == null ? '' : ', this month in ${sharedSpoken(s.income, data.currency, hidden: hidden)}, out ${sharedSpoken(s.expense, data.currency, hidden: hidden)}'}'
          ', you are ${roleLabel(data.role).toLowerCase()}',
      child: ExcludeSemantics(
        child: Slab(
          tint: c.hero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Shared balance', style: t.bodyMedium)),
                  StatusPill(
                    icon: data.canAdd ? LucideIcons.pencil : LucideIcons.eye,
                    label: roleLabel(data.role),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              HeroFigure(
                text: money(total),
                paise: hidden ? null : total,
                format: (v) => formatMinor(v, data.currency),
                style: displayMoney(context, size: 40),
              ),
              const SizedBox(height: AppSpace.m),
              Row(
                children: [
                  flow('In this month', s?.income, c.income),
                  const SizedBox(width: AppSpace.m),
                  flow('Out this month', s?.expense, c.expense),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One shared ledger row: what, where and who added it. A transfer to an account that is not shared shows no
/// destination.
class SharedTxnRow extends StatelessWidget {
  const SharedTxnRow({
    super.key,
    required this.row,
    required this.currency,
    required this.hidden,
    this.accountName,
    this.transferName,
  });
  final SharedTransaction row;

  /// Names from the shared accounts; null for an account that is not shared, which is never named.
  final String? accountName;
  final String? transferName;
  final String currency;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final style = categoryStyle(row.isTransfer ? 'transfer' : row.category);
    final title = row.isTransfer
        ? (row.account == null && transferName != null
              ? 'Transfer in'
              : (transferName == null
                    ? 'Transfer'
                    : 'Transfer to $transferName'))
        : (row.description ?? categoryLabel(row.category));
    final by = row.addedBy == null ? '' : ', added by ${row.addedBy}';
    final sub =
        '${[?accountName, DateFormat('d MMM').format(row.date)].join(', ')}$by';
    final amount = hidden
        ? '••••'
        : (row.isTransfer
              ? formatMinor(row.amount, currency)
              : formatSignedMinor(
                  row.amount,
                  currency,
                  isCredit: row.isIncome,
                ));
    final color = row.isTransfer
        ? c.ink
        : (row.isIncome ? c.income : c.expense);
    return Semantics(
      label:
          '$title, ${hidden ? 'amount hidden' : '${row.isIncome ? 'received' : 'spent'} ${spokenMinor(row.amount, currency)}'}, $sub',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.gutter,
          vertical: AppSpace.m,
        ),
        child: Row(
          children: [
            RowIcon(style.icon, color: style.color),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                  ),
                  Text(sub, style: t.bodySmall),
                  // At large text the amount drops under the words instead of squeezing them.
                  if (large)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.xs),
                      child: Text(
                        amount,
                        style: moneyStyle(context, size: 15, color: color),
                      ),
                    ),
                ],
              ),
            ),
            if (!large) ...[
              const SizedBox(width: AppSpace.s),
              Text(amount, style: moneyStyle(context, size: 15, color: color)),
            ],
          ],
        ),
      ),
    );
  }
}

/// This month's budgets of the household. Loads on its own: its failure never hides the accounts. The totals count
/// the owner's spending across all their accounts, so the section says so.
class SharedBudgets extends ConsumerWidget {
  const SharedBudgets({
    super.key,
    required this.ownerId,
    required this.currency,
    required this.hidden,
  });
  final String ownerId;
  final String currency;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgets = ref.watch(sharedBudgetsProvider(ownerId));
    final t = Theme.of(context).textTheme;
    return switch (budgets) {
      AsyncData(:final value) when value.isEmpty => const SizedBox.shrink(),
      AsyncData(:final value) => GroupedSection(
        header: 'Budgets this month',
        footer: 'These totals count all of their spending, not only the shared accounts.',
        dividerIndent: AppSpace.gutter,
        children: [for (final b in value) _row(context, b, t)],
      ),
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.s),
        child: InlineMessage(
          icon: Icons.info_outline,
          message: householdMessage(error),
          action: TextButton(
            onPressed: () => ref.invalidate(sharedBudgetsProvider(ownerId)),
            child: const Text('Try again'),
          ),
        ),
      ),
      _ => const SkeletonRows(count: 2),
    };
  }

  Widget _row(BuildContext context, Budget b, TextTheme t) {
    String money(int v) => sharedMoney(v, currency, hidden: hidden);
    final color = budgetColor(context, b.level);
    final word = b.level == BudgetLevel.over
        ? '${money(-b.left)} over'
        : '${money(b.left)} left';
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.gutter,
        vertical: AppSpace.m,
      ),
      child: Semantics(
        container: true,
        label:
            '${categoryLabel(b.category)}, ${hidden ? 'amounts hidden' : '${spokenMinor(b.spent, currency)} of ${spokenMinor(b.limit, currency)}, ${b.percent} percent'}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    categoryLabel(b.category),
                    style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(width: AppSpace.s),
                // At large text the state word may be wider than the row: it wraps instead of pushing past the edge.
                Flexible(child: Text(word, style: t.bodyMedium, textAlign: TextAlign.end)),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Text('${money(b.spent)} of ${money(b.limit)}', style: t.bodySmall),
            const SizedBox(height: AppSpace.s),
            GlowBar(value: b.limit <= 0 ? 0 : b.spent / b.limit, color: color),
          ],
        ),
      ),
    );
  }
}
