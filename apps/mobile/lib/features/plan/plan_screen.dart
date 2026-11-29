import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/anomalies.dart';
import '../../core/api/bills_api.dart' show BillsResult;
import '../../core/api/tax_api.dart' show TaxSummary;
import '../../core/api/weekly_review_api.dart';
import '../../core/weekly_review.dart';
import '../../core/bills.dart';
import '../../core/budgets.dart';
import '../../core/cash.dart';
import '../../core/net_worth.dart';
import '../../core/credit_cards.dart';
import '../../core/forecast.dart';
import '../../core/goals.dart';
import '../../core/holdings.dart';
import '../../core/home.dart';
import '../../core/loans.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/sinking_funds.dart';
import '../../core/spend_limit.dart';
import '../../core/subscriptions.dart';
import '../../core/tax.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/window_class.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'plan_figures.dart';

/// The tools behind the Plan page. [PlanEntry.section] picks the live figure a
/// ready tile shows.
enum PlanSection { accounts, budgets, envelopes, goals, spendLimit, loans, cards, recurring, subscriptions, analytics, bills, cash, forecast, sinkingFunds, investments, weeklyReview, netWorth, tax, bankSync, anomalies, household }

/// One tool on the Plan page. A section with no [route] yet is shown under
/// "Soon" and does nothing; the ticket that builds the screen adds its route
/// here and in `lib/router.dart`.
class PlanEntry {
  const PlanEntry({
    required this.section,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.route,
  });
  final PlanSection section;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String? route;

  bool get ready => route != null;
}

class PlanGroup {
  const PlanGroup(this.header, this.entries);
  final String header;
  final List<PlanEntry> entries;
}

/// Everything the Plan page lists. Add a route to an entry when its screen ships.
const planGroups = [
  PlanGroup('Money', [
    PlanEntry(
      section: PlanSection.accounts,
      title: 'Accounts',
      subtitle: 'Banks, cards, cash and wallets',
      icon: LucideIcons.landmark,
      color: RowColors.blue,
      route: '/accounts',
    ),
    PlanEntry(
      section: PlanSection.bankSync,
      title: 'Bank sync',
      subtitle: 'Pull transactions from your bank',
      icon: LucideIcons.landmark,
      color: RowColors.indigo,
      route: '/settings/bank-sync',
    ),
    PlanEntry(
      section: PlanSection.budgets,
      title: 'Budgets',
      subtitle: 'Monthly limits by category',
      icon: LucideIcons.chartPie,
      color: RowColors.green,
      route: '/plan/budgets',
    ),
    PlanEntry(
      section: PlanSection.envelopes,
      title: 'Envelopes',
      subtitle: 'Give every rupee a job',
      icon: LucideIcons.mailOpen,
      color: RowColors.teal,
      route: '/plan/envelopes',
    ),
    PlanEntry(
      section: PlanSection.goals,
      title: 'Goals',
      subtitle: 'Save toward something',
      icon: LucideIcons.flag,
      color: RowColors.purple,
      route: '/plan/goals',
    ),
    PlanEntry(
      section: PlanSection.sinkingFunds,
      title: 'Sinking funds',
      subtitle: 'Set money aside for yearly costs',
      icon: LucideIcons.piggyBank,
      color: RowColors.indigo,
      route: '/plan/funds',
    ),
    PlanEntry(
      section: PlanSection.investments,
      title: 'Investments',
      subtitle: 'Holdings, SIPs, gold and deposits',
      icon: LucideIcons.chartNoAxesCombined,
      color: RowColors.green,
      route: '/plan/investments',
    ),
    PlanEntry(
      section: PlanSection.spendLimit,
      title: 'Spend limit',
      subtitle: 'A daily and weekly limit that warns you',
      icon: LucideIcons.gauge,
      color: RowColors.teal,
      route: '/plan/spend-limit',
    ),
    PlanEntry(
      section: PlanSection.cash,
      title: 'Cash',
      subtitle: 'In hand and ATM withdrawals',
      icon: LucideIcons.banknote,
      color: RowColors.yellow,
      route: '/plan/cash',
    ),
  ]),
  PlanGroup('Credit and repeating', [
    PlanEntry(
      section: PlanSection.loans,
      title: 'Loans',
      subtitle: 'Money lent and borrowed',
      icon: LucideIcons.handshake,
      color: RowColors.amber,
      route: '/plan/loans',
    ),
    PlanEntry(
      section: PlanSection.cards,
      title: 'Credit cards',
      subtitle: 'Dues, limits and statements',
      icon: LucideIcons.creditCard,
      color: RowColors.indigo,
      route: '/plan/credit-cards',
    ),
    PlanEntry(
      section: PlanSection.recurring,
      title: 'Recurring',
      subtitle: 'Salary, rent and EMIs',
      icon: LucideIcons.repeat,
      color: RowColors.teal,
      route: '/plan/recurring',
    ),
    PlanEntry(
      section: PlanSection.subscriptions,
      title: 'Subscriptions',
      subtitle: 'What repeats, and what it costs a year',
      icon: LucideIcons.layers,
      color: RowColors.purple,
      route: '/plan/subscriptions',
    ),
    PlanEntry(
      section: PlanSection.bills,
      title: 'Bills',
      subtitle: 'Due dates and reminders',
      icon: LucideIcons.calendarClock,
      color: RowColors.yellow,
      route: '/plan/bills',
    ),
  ]),
  PlanGroup('Insights', [
    PlanEntry(
      section: PlanSection.netWorth,
      title: 'Net worth',
      subtitle: 'What you own minus what you owe',
      icon: LucideIcons.chartNoAxesCombined,
      color: RowColors.green,
      route: '/plan/net-worth',
    ),
    PlanEntry(
      section: PlanSection.analytics,
      title: 'Analytics',
      subtitle: 'Where your money went',
      icon: LucideIcons.chartLine,
      color: RowColors.pink,
      route: '/plan/analytics',
    ),
    PlanEntry(
      section: PlanSection.forecast,
      title: 'Forecast',
      subtitle: 'Where your balance is heading',
      icon: LucideIcons.chartSpline,
      color: RowColors.teal,
      route: '/plan/forecast',
    ),
    PlanEntry(
      section: PlanSection.weeklyReview,
      title: 'Weekly review',
      subtitle: 'Last week, in a few lines',
      icon: LucideIcons.calendarRange,
      color: RowColors.blue,
      route: '/plan/weekly-review',
    ),
    PlanEntry(
      section: PlanSection.anomalies,
      title: 'Unusual spending',
      subtitle: 'Large spends and double charges, flagged',
      icon: LucideIcons.shieldAlert,
      color: RowColors.amber,
      route: '/plan/anomalies',
    ),
    PlanEntry(
      section: PlanSection.tax,
      title: 'Tax year',
      subtitle: 'Deductible spending and totals',
      icon: LucideIcons.fileText,
      color: RowColors.indigo,
      route: '/plan/tax',
    ),
    PlanEntry(
      section: PlanSection.household,
      title: 'Household',
      subtitle: 'Share accounts with family',
      icon: LucideIcons.users,
      color: RowColors.teal,
      route: '/plan/household',
    ),
  ]),
];

/// The budgets month Plan summarises: always this month, whatever month the
/// Budgets screen was left on (same key, so both share one fetch).
DateTime _thisMonth() {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
}

/// Plan (pushed from Overview): the home of everything beyond the daily view. Leads with what
/// is left to spend this month, then one tile per tool with a live figure.
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(budgetsProvider);
    ref.invalidate(managedAccountsProvider);
    await Future.wait([
      ref.read(budgetsProvider(_thisMonth()).future).then<void>((_) {}).catchError((_) {}),
      ref.read(managedAccountsProvider.future).then<void>((_) {}).catchError((_) {}),
      ref.read(goalsProvider.notifier).refresh().catchError((_) {}),
      ref.read(loansProvider.notifier).refresh().catchError((_) {}),
    ]);
    ref.invalidate(billsProvider);
    ref.invalidate(taxSummaryProvider);
    ref.invalidate(anomalyOpenCountProvider);
    ref.invalidate(holdingsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    // Each group arrives a beat after the one above (Entrance caps the delay).
    final sections = <Widget>[];
    var at = 1;
    for (final g in planGroups) {
      final ready = g.entries.where((e) => e.ready).toList();
      final soon = g.entries.where((e) => !e.ready).toList();
      sections.addAll([
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.l, AppSpace.xs, AppSpace.s),
          child: Semantics(
            header: true,
            child: Text(g.header, style: t.titleMedium?.copyWith(color: c.ink2)),
          ),
        ),
        if (ready.isNotEmpty) _Tiles(entries: ready, firstIndex: at),
        if (soon.isNotEmpty) staggered(at, _Soon(entries: soon)),
      ]);
      at += g.entries.length;
    }
    return DetailScaffold(
      title: 'Plan',
      onRefresh: () => _refresh(ref),
      children: [
        staggered(0, const _Hero()),
        ...sections,
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

/// Past this text scale a two-up row no longer fits a word like "Accounts",
/// so tiles go one to a row and the hero ring moves above its text.
bool _bigText(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// Text inside a ring: the ring is a fixed size, so its label stops growing
/// at 120% (the figure beside it keeps the user's size).
Widget _ringLabel(BuildContext context, String text, TextStyle? style) => MediaQuery.withClampedTextScaling(
  maxScaleFactor: 1.2,
  child: FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, style: style),
  ),
);

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// What is left to spend this month, the one loud thing on the page.
class _Hero extends ConsumerWidget {
  const _Hero();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = _thisMonth();
    final budgets = ref.watch(budgetsProvider(month));
    final accounts = ref.watch(managedAccountsProvider);
    final hidden = ref.watch(balanceHiddenProvider);

    final totals = budgets.hasValue ? BudgetTotals.of(budgets.requireValue) : null;
    if (totals != null) {
      return _LeftHero(totals: totals, month: month, hidden: hidden);
    }

    final worth = accounts.hasValue ? AccountTotals.of(accounts.requireValue) : null;
    if (budgets.hasValue || budgets.hasError) {
      if (worth != null) return _WorthHero(worth: worth, hidden: hidden);
      if (accounts.hasValue || accounts.hasError || budgets.hasError) {
        return const _InviteHero();
      }
    }
    return const _HeroSkeleton();
  }
}

class _LeftHero extends StatelessWidget {
  const _LeftHero({required this.totals, required this.month, required this.hidden});
  final BudgetTotals totals;
  final DateTime month;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final monthName = DateFormat('MMMM').format(month);
    final over = totals.over;
    final near = !over && totals.percent >= 80;
    final tone = over ? c.expense : (near ? c.amber : c.income);
    final label = over ? 'Over budget in $monthName' : 'Left to spend in $monthName';
    final shown = over ? -totals.left : totals.left;
    final detail = '${_money(totals.spent, hidden)} spent of ${_money(totals.planned, hidden)}';
    final ring = ProgressRing(
      value: totals.used,
      color: tone,
      size: 76,
      stroke: 8,
      child: _ringLabel(context, '${totals.percent}%', t.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodyMedium),
        const SizedBox(height: AppSpace.xs),
        HeroFigure(
          text: _money(shown, hidden),
          paise: hidden ? null : shown,
          format: formatRupees,
          style: displayMoney(context, size: 40, color: over ? c.expense : c.ink),
        ),
        const SizedBox(height: AppSpace.s),
        Text(detail, style: t.bodySmall),
      ],
    );
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      onTap: () => context.push('/plan/budgets'),
      semanticLabel:
          '$label, ${hidden ? 'hidden' : spokenPaise(shown)}, $detail, ${totals.percent} percent used. Opens budgets',
      child: _bigText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ring,
                const SizedBox(height: AppSpace.m),
                text,
              ],
            )
          : Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: AppSpace.m),
                ring,
              ],
            ),
    );
  }
}

class _WorthHero extends StatelessWidget {
  const _WorthHero({required this.worth, required this.hidden});
  final AccountTotals worth;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final n = worth.count;
    return Slab(
      tint: c.hero,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      onTap: () => context.go('/accounts'),
      semanticLabel: 'Across your accounts, ${hidden ? 'hidden' : spokenPaise(worth.total)}. Opens accounts',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Across your accounts', style: t.bodyMedium),
          const SizedBox(height: AppSpace.xs),
          HeroFigure(
            text: _money(worth.total, hidden),
            paise: hidden ? null : worth.total,
            format: formatRupees,
            style: displayMoney(context, size: 40, color: worth.total < 0 ? c.expense : c.ink),
          ),
          const SizedBox(height: AppSpace.s),
          Text('$n ${n == 1 ? 'account' : 'accounts'}. Set a budget to see what is left to spend.', style: t.bodySmall),
        ],
      ),
    );
  }
}

class _InviteHero extends StatelessWidget {
  const _InviteHero();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Slab(
      tint: c.hero,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      onTap: () => context.push('/plan/budgets'),
      semanticLabel: 'Set a monthly budget. Opens budgets',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Plan your month', style: t.titleLarge),
                const SizedBox(height: AppSpace.xs),
                Text('Set a limit for a category and see how much is left as you spend.', style: t.bodyMedium),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.m),
          Icon(LucideIcons.chevronRight, color: c.ink3),
        ],
      ),
    );
  }
}

class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Slab(
      radius: AppRadii.xl,
      padding: EdgeInsets.all(AppSpace.l - 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 140, child: Skeleton(height: 14, radius: 7)),
                SizedBox(height: AppSpace.m),
                SizedBox(width: 190, child: Skeleton(height: 36, radius: 10)),
                SizedBox(height: AppSpace.m),
                SizedBox(width: 160, child: Skeleton(height: 12, radius: 6)),
              ],
            ),
          ),
          SizedBox(width: 76, height: 76, child: Skeleton(height: 76, radius: 38)),
        ],
      ),
    );
  }
}

/// The live tools as tiles, two to a row (three on an expanded window); one left alone takes the full row.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.entries, required this.firstIndex});
  final List<PlanEntry> entries;
  final int firstIndex;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    // Three to a row where the window is wide (the column grows with it), two on a phone, one at big text.
    final perRow = _bigText(context) ? 1 : (windowClassOf(context) == WindowClass.expanded ? 3 : 2);
    for (var i = 0; i < entries.length; i += perRow) {
      final pair = entries.skip(i).take(perRow).toList();
      if (rows.isNotEmpty) rows.add(const SizedBox(height: AppSpace.m));
      rows.add(
        pair.length == 1
            ? staggered(firstIndex + i, _Tile(entry: pair[0], wide: true))
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (j, e) in pair.indexed) ...[
                      if (j > 0) const SizedBox(width: AppSpace.m),
                      Expanded(child: staggered(firstIndex + i + j, _Tile(entry: e))),
                    ],
                  ],
                ),
              ),
      );
    }
    return Column(children: rows);
  }
}

/// What a tile shows under its title once its numbers have loaded.
class _Live {
  const _Live({this.caption, this.figure, this.figureText, this.ring, this.ringLabel, this.tone, this.spoken});
  final String? caption;

  /// A money figure that counts up; when null the caption stands alone.
  final int? figure;

  /// Shown in place of [figure] when it must not be (hidden balances).
  final String? figureText;
  final double? ring;
  final String? ringLabel;
  final Color? tone;
  final String? spoken;
}

class _Tile extends ConsumerWidget {
  const _Tile({required this.entry, this.wide = false});
  final PlanEntry entry;
  final bool wide;

  /// Null while loading; falls back to the plain subtitle on errors or
  /// when there is nothing to show yet.
  (_Live?, bool) _live(WidgetRef ref, bool hidden) {
    final c = ref.context.colors;
    switch (entry.section) {
      case PlanSection.accounts:
        final a = ref.watch(managedAccountsProvider);
        if (a.isLoading && !a.hasValue) return (null, true);
        final w = a.hasValue ? AccountTotals.of(a.requireValue) : null;
        if (w == null) return (const _Live(), false);
        return (
          _Live(
            figure: hidden ? null : w.total,
            figureText: hidden ? '••••' : null,
            caption: '${w.count} ${w.count == 1 ? 'account' : 'accounts'}',
            spoken: '${w.count} ${w.count == 1 ? 'account' : 'accounts'}, ${hidden ? 'hidden' : spokenPaise(w.total)}',
          ),
          false,
        );
      case PlanSection.budgets:
        final b = ref.watch(budgetsProvider(_thisMonth()));
        if (b.isLoading && !b.hasValue) return (null, true);
        final tot = b.hasValue ? BudgetTotals.of(b.requireValue) : null;
        if (tot == null) return (const _Live(), false);
        final tone = tot.over ? c.expense : (tot.percent >= 80 ? c.amber : c.income);
        return (
          _Live(
            figure: hidden ? null : tot.left.abs(),
            figureText: hidden ? '••••' : null,
            caption: tot.over ? 'over budget' : 'left to spend',
            ring: tot.used,
            ringLabel: '${tot.percent}%',
            tone: tone,
            spoken:
                '${tot.percent} percent used, ${hidden ? 'hidden' : '${spokenPaise(tot.left.abs())} ${tot.over ? 'over' : 'left'}'}',
          ),
          false,
        );
      case PlanSection.goals:
        final g = ref.watch(goalsProvider);
        if (g.isLoading && !g.hasValue) return (null, true);
        final goals = g.hasValue ? g.requireValue : const [];
        final near = nearestGoal([...goals]);
        if (near == null) {
          final done = goals.where((x) => x.reached).length;
          return (
            _Live(caption: done > 0 ? '$done reached' : null, spoken: done > 0 ? '$done goals reached' : null),
            false,
          );
        }
        return (
          _Live(
            caption: '${near.icon ?? '🎯'} ${near.name}',
            ring: near.progress,
            ringLabel: '${(near.progress * 100).floor()}%',
            tone: RowColors.purple,
            spoken: '${near.name}, ${(near.progress * 100).floor()} percent saved',
          ),
          false,
        );
      case PlanSection.sinkingFunds:
        final sf = ref.watch(sinkingFundsProvider);
        if (sf.isLoading && !sf.hasValue) return (null, true);
        final res = sf.hasValue ? sf.requireValue : null;
        if (res == null || res.funds.isEmpty) return (const _Live(), false);
        final tot = res.totals;
        final allFull = tot.remaining <= 0;
        return (
          _Live(
            figure: hidden ? null : (allFull ? tot.savedAmount : tot.monthlyNeeded),
            figureText: hidden ? '••••' : null,
            caption: allFull ? 'saved, all full' : 'a month to set aside',
            ring: tot.progress,
            ringLabel: '${(tot.progress * 100).floor()}%',
            tone: allFull ? RowColors.yellow : c.hero,
            spoken:
                '${tot.count} ${tot.count == 1 ? 'fund' : 'funds'}, ${hidden ? 'hidden' : '${spokenPaise(allFull ? tot.savedAmount : tot.monthlyNeeded)} ${allFull ? 'saved' : 'a month to set aside'}'}',
          ),
          false,
        );
      case PlanSection.investments:
        final hv = ref.watch(holdingsProvider);
        if (hv.isLoading && !hv.hasValue) return (null, true);
        final hr = hv.hasValue ? hv.requireValue : null;
        if (hr == null || hr.isEmpty) return (const _Live(), false);
        final ht = hr.totals;
        final hUp = ht.gain > 0;
        final hDown = ht.gain < 0;
        final hWord = hUp ? 'up' : (hDown ? 'down' : 'no change');
        final hPct = ht.gainPercent == null
            ? ''
            : ' ${ht.gainPercent!.abs().toStringAsFixed(ht.gainPercent!.abs() == ht.gainPercent!.abs().roundToDouble() ? 0 : 1)}%';
        return (
          _Live(
            figure: hidden ? null : ht.value,
            figureText: hidden ? '••••' : null,
            caption: hUp || hDown ? '$hWord$hPct' : 'worth now',
            tone: hDown ? c.expense : (hUp ? c.income : null),
            spoken:
                '${ht.count} ${ht.count == 1 ? 'investment' : 'investments'}, ${hidden ? 'hidden' : '${spokenPaise(ht.value)} now'}, $hWord${hPct.isEmpty ? '' : hPct.replaceFirst('%', ' percent')}',
          ),
          false,
        );
      case PlanSection.spendLimit:
        final home = ref.watch(homeProvider);
        if (home.isLoading && !home.hasValue) return (null, true);
        final lim = home.value?.spendLimit;
        final lead = lim?.lead;
        if (lim == null || lead == null) {
          final paused = lim != null && lim.paused;
          return (_Live(caption: paused ? 'paused' : 'not set', spoken: paused ? 'paused' : 'not set'), false);
        }
        final bar = lead.bar;
        final over = bar.over;
        final fraction = (bar.limit ?? 0) == 0 ? 0.0 : (bar.spent / bar.limit!).clamp(0.0, 1.0);
        final tone = over ? c.expense : ((bar.percent ?? 0) >= lim.alertAt ? c.amber : c.income);
        final left = bar.left ?? 0;
        return (
          _Live(
            figure: hidden ? null : left.abs(),
            figureText: hidden ? '••••' : null,
            caption: over ? 'over ${lead.window}' : 'left ${lead.window}',
            ring: fraction,
            ringLabel: '${bar.percent ?? 0}%',
            tone: tone,
            spoken:
                '${hidden ? 'amount hidden' : '${spokenPaise(left.abs())} ${over ? 'over' : 'left'}'} ${lead.window}, ${bar.percent ?? 0} percent used',
          ),
          false,
        );
      case PlanSection.cards:
        final cc = ref.watch(creditSummaryProvider);
        if (cc.isLoading && !cc.hasValue) return (null, true);
        final sum = cc.hasValue ? cc.requireValue : null;
        if (sum == null || sum.cards.isEmpty) return (const _Live(), false);
        final due = sum.totalPayableStatementDue;
        final tone = sum.anyOverdue ? c.expense : (due > 0 ? c.amber : c.income);
        return (
          _Live(
            figure: due > 0 && !hidden ? due : null,
            figureText: due > 0 ? (hidden ? '••••' : null) : null,
            caption: due > 0 ? (sum.anyOverdue ? 'overdue' : 'due on cards') : 'nothing due',
            ring: sum.used,
            ringLabel: '${(sum.used * 100).round()}%',
            tone: tone,
            spoken: due > 0
                ? '${hidden ? 'amount hidden' : spokenPaise(due)} due on cards${sum.anyOverdue ? ', overdue' : ''}'
                : 'nothing due on cards',
          ),
          false,
        );
      case PlanSection.cash:
        final cs = ref.watch(cashProvider);
        if (cs.isLoading && !cs.hasValue) return (null, true);
        final sum = cs.hasValue ? cs.requireValue : null;
        final acct = sum?.account;
        if (sum == null || acct == null) return (const _Live(), false);
        return (
          _Live(
            figure: hidden ? null : acct.balance,
            figureText: hidden ? '••••' : null,
            caption: sum.isLow ? 'running low' : 'in hand',
            tone: sum.isLow ? c.amber : null,
            spoken:
                '${hidden ? 'amount hidden' : spokenPaise(acct.balance)} in cash${sum.isLow ? ', running low' : ''}',
          ),
          false,
        );
      case PlanSection.netWorth:
        final nw = ref.watch(netWorthProvider);
        if (nw.isLoading && !nw.hasValue) return (null, true);
        final worth = nw.hasValue ? nw.requireValue : null;
        if (worth == null || worth.isEmpty) return (const _Live(), false);
        final up = worth.change.amount > 0;
        final down = worth.change.amount < 0 && worth.change.since != null;
        final negative = worth.netWorth < 0;
        return (
          _Live(
            figure: hidden ? null : worth.netWorth.abs(),
            figureText: hidden ? '••••' : null,
            caption: negative
                ? 'more owed than owned'
                : (up || down ? '${up ? 'up' : 'down'} ${ref.watch(netWorthRangeProvider).since}' : 'net worth'),
            tone: down || negative ? c.expense : (up ? c.income : null),
            spoken:
                '${negative ? 'minus ' : ''}${hidden ? 'amount hidden' : spokenPaise(worth.netWorth.abs())} net worth${up ? ', up' : (down ? ', down' : '')}',
          ),
          false,
        );
      case PlanSection.loans:
        final l = ref.watch(loansProvider);
        if (l.isLoading && !l.hasValue) return (null, true);
        final tot = l.hasValue ? LoanTotals.of(l.requireValue) : null;
        if (tot == null || tot.open == 0) return (const _Live(), false);
        return (
          _Live(
            figure: hidden ? null : tot.net.abs(),
            figureText: hidden ? '••••' : null,
            caption: tot.net >= 0 ? 'owed to you' : 'you owe',
            spoken:
                '${tot.open} open ${tot.open == 1 ? 'loan' : 'loans'}, ${hidden ? 'hidden' : '${spokenPaise(tot.net.abs())} ${tot.net >= 0 ? 'owed to you' : 'you owe'}'}',
          ),
          false,
        );
      case PlanSection.subscriptions:
        final sub = ref.watch(subscriptionsProvider);
        if (sub.isLoading && !sub.hasValue) return (null, true);
        final g = sub.hasValue ? SubscriptionGroups.of(sub.requireValue) : null;
        if (g == null || g.counted.isEmpty) return (const _Live(), false);
        final n = g.counted.length;
        return (
          _Live(
            figure: hidden ? null : g.monthly,
            figureText: hidden ? '••••' : null,
            caption: 'a month, $n active',
            spoken:
                '$n ${n == 1 ? 'subscription' : 'subscriptions'}, ${hidden ? 'hidden' : '${spokenPaise(g.monthly)} a month'}',
          ),
          false,
        );
      case PlanSection.bills:
        final bl = ref.watch(billsProvider);
        if (bl.isLoading && !bl.hasValue) return (null, true);
        final BillsResult? res = bl.hasValue ? bl.requireValue : null;
        if (res == null) return (const _Live(), false);
        if (res.bills.isEmpty) {
          return (_Live(caption: 'nothing due soon', spoken: 'nothing due in the next ${res.days} days'), false);
        }
        final tot = BillTotals.of(res.bills);
        final tone = tot.overdue > 0 ? c.expense : (tot.soon > 0 ? c.amber : RowColors.yellow);
        final what = tot.overdue > 0 ? '${tot.overdue} overdue' : 'due in ${res.days} days';
        return (
          _Live(
            figure: hidden ? null : tot.total,
            figureText: hidden ? '••••' : null,
            caption: what,
            tone: tone,
            spoken:
                '${tot.count} ${tot.count == 1 ? 'bill' : 'bills'}, ${hidden ? 'hidden' : spokenPaise(tot.total)}, $what',
          ),
          false,
        );
      case PlanSection.forecast:
        final f = ref.watch(forecastProvider(30));
        if (f.isLoading && !f.hasValue) return (null, true);
        final tile = f.hasValue ? tileOf(f.requireValue) : null;
        if (tile == null) return (const _Live(), false);
        return (
          _Live(
            figure: hidden ? null : tile.paise,
            figureText: hidden ? '••••' : null,
            caption: tile.caption,
            tone: tile.short ? c.expense : null,
            spoken: '${hidden ? 'amount hidden' : spokenPaise(tile.paise)} ${tile.caption}',
          ),
          false,
        );
      case PlanSection.tax:
        // Plain until the Tax screen has been opened once: the figure is a whole year's summary, not worth a request
        // on every Plan visit. After that this reuses the same provider the screen shows (this financial year).
        if (!ref.watch(taxOpenedProvider)) return (const _Live(), false);
        final tx = ref.watch(taxSummaryProvider(null));
        if (tx.isLoading && !tx.hasValue) return (null, true);
        final TaxSummary? year = tx.hasValue ? tx.requireValue : null;
        if (year == null || year.isEmpty) return (const _Live(), false);
        return (
          _Live(
            figure: hidden ? null : year.deductible,
            figureText: hidden ? '••••' : null,
            caption: 'deductible in ${year.label}',
            spoken: '${hidden ? 'amount hidden' : spokenPaise(year.deductible)} deductible in ${year.label}',
          ),
          false,
        );
      case PlanSection.anomalies:
        final an = ref.watch(anomalyOpenCountProvider);
        if (an.isLoading && !an.hasValue) return (null, true);
        final n = an.hasValue ? an.requireValue : null;
        if (n == null) return (const _Live(), false);
        if (n == 0) return (const _Live(caption: 'nothing to check', spoken: 'nothing to check'), false);
        return (_Live(figureText: '$n', caption: 'to check', tone: c.amber, spoken: '$n to check'), false);
      case PlanSection.weeklyReview:
        final wr = ref.watch(weeklyReviewProvider(null));
        if (wr.isLoading && !wr.hasValue) return (null, true);
        final WeeklyReview? rev = wr.hasValue ? wr.requireValue : null;
        if (rev == null) return (const _Live(), false);
        if (rev.quiet) return (const _Live(caption: 'a quiet week', spoken: 'a quiet week'), false);
        final ch = WeekChange.of(rev.totals);
        final word = switch (ch.trend) {
          Trend.down => 'down ${ch.percent}%',
          Trend.up => 'up ${ch.percent}%',
          Trend.same => 'same as before',
          Trend.none => 'spent last week',
        };
        return (
          _Live(
            figure: hidden ? null : rev.totals.spent,
            figureText: hidden ? '••••' : null,
            caption: word,
            tone: ch.trend == Trend.up ? c.amber : (ch.trend == Trend.down ? c.income : null),
            spoken: 'last week, ${hidden ? 'hidden' : '${spokenPaise(rev.totals.spent)} spent'}, $word',
          ),
          false,
        );
      default:
        return (const _Live(), false);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final hidden = ref.watch(balanceHiddenProvider);
    final (live, loading) = _live(ref, hidden);
    final l = live ?? const _Live();
    final ring = l.ring == null
        ? null
        : ProgressRing(
            value: l.ring!,
            color: l.tone ?? entry.color,
            size: 48,
            stroke: 5,
            child: _ringLabel(
              context,
              l.ringLabel ?? '',
              t.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: c.ink),
            ),
          );

    Widget figure;
    if (loading) {
      figure = const SizedBox(width: 90, child: Skeleton(height: 18, radius: 9));
    } else if (l.figure != null || l.figureText != null) {
      figure = HeroFigure(
        text: l.figureText ?? '',
        paise: l.figure,
        format: formatRupees,
        style: moneyStyle(context, size: 24),
      );
    } else {
      figure = const SizedBox.shrink();
    }
    final captionText = loading
        ? null
        : (l.caption ?? (l.figure == null && l.figureText == null ? entry.subtitle : null));
    final semantic = loading ? '${entry.title}, loading' : '${entry.title}, ${l.spoken ?? entry.subtitle}';

    final head = Row(
      children: [
        RowIcon(entry.icon, color: entry.color),
        const Spacer(),
        ?ring,
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(entry.title, style: t.titleSmall),
        const SizedBox(height: AppSpace.xs),
        figure,
        if (captionText != null) ...[
          if (l.figure != null || l.figureText != null) const SizedBox(height: 2),
          Text(captionText, style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ],
    );

    return Slab(
      tint: loading ? null : (l.tone ?? (l.figure != null || l.figureText != null ? entry.color : null)),
      padding: const EdgeInsets.all(AppSpace.m + 2),
      // The Accounts tab is switched to; every other page (Plan's own and Profile's) is pushed over the tabs.
      onTap: () => entry.route == '/accounts' ? context.go('/accounts') : context.push(entry.route!),
      semanticLabel: '$semantic. Opens ${entry.title.toLowerCase()}',
      child: wide
          ? Row(
              children: [
                RowIcon(entry.icon, color: entry.color),
                const SizedBox(width: AppSpace.m),
                Expanded(child: body),
                const SizedBox(width: AppSpace.m),
                ?ring,
                if (ring == null) Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                head,
                const SizedBox(height: AppSpace.m),
                body,
              ],
            ),
    );
  }
}

/// Tools not built yet, in one quiet block. They do nothing when tapped.
class _Soon extends StatelessWidget {
  const _Soon({required this.entries});
  final List<PlanEntry> entries;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Slab(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs, horizontal: AppSpace.m + 2),
      child: Column(
        children: [
          for (final (i, e) in entries.indexed) ...[
            if (i > 0) Divider(height: 1, indent: AppSpace.xl + AppSpace.m, color: c.line2),
            Semantics(
              label: '${e.title}, coming soon',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.m),
                child: Row(
                  children: [
                    RowIcon(e.icon, color: c.ink3),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.title, style: t.titleSmall?.copyWith(color: c.ink2)),
                          Text(e.subtitle, style: t.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.s),
                    const StatusPill(icon: LucideIcons.clock, label: 'Soon'),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
