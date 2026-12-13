import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/budgets.dart';
import '../../core/categories.dart';
import '../../core/plan.dart';
import '../../core/credit_cards.dart';
import '../../core/api/plan_api.dart' show PlanBasis;
import '../../core/api/recurring_api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/recurring.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/window_class.dart';
import '../../shared/error_text.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'bucket_budgets.dart';
import 'month_end_card.dart';
import 'plan_figures.dart';
import 'plan_hero.dart';
import 'split_card.dart';
import '../../core/dates.dart';

/// The tools behind the Plan page. [PlanEntry.section] picks the live figure a
/// ready tile shows.
enum PlanSection { accounts, budgets, cards, recurring }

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
      section: PlanSection.budgets,
      title: 'Budgets',
      subtitle: 'Monthly limits per category',
      icon: LucideIcons.wallet,
      color: RowColors.green,
      route: '/plan/budgets',
    ),
    PlanEntry(
      section: PlanSection.cards,
      title: 'Credit cards',
      subtitle: 'What you owe and when it is due',
      icon: LucideIcons.creditCard,
      color: RowColors.indigo,
      route: '/plan/credit-cards',
    ),
    PlanEntry(
      section: PlanSection.recurring,
      title: 'Bills and recurring',
      subtitle: 'Rent, subscriptions and salary that repeat',
      icon: LucideIcons.calendarClock,
      color: RowColors.amber,
      route: '/plan/recurring',
    ),
  ]),
];

/// The budgets month Plan summarises: always this month, whatever month the
/// Budgets screen was left on (same key, so both share one fetch).
DateTime _thisMonth(DateTime now) => DateTime(now.year, now.month);

/// Plan (pushed from Overview): the home of everything beyond the daily view. Leads with what
/// is left to spend this month, then one tile per tool with a live figure.
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(planProvider);
    ref.invalidate(budgetsProvider);
    ref.invalidate(accountsProvider);
    ref.invalidate(creditSummaryProvider);
    ref.invalidate(recurringProvider);
    await Future.wait([
      ref.read(budgetsProvider(_thisMonth(ref.read(zonedNowProvider))).future).then<void>((_) {}).catchError((_) {}),
      ref.read(accountsProvider.future).then<void>((_) {}).catchError((_) {}),
      ref.read(planProvider(ref.read(planMonthProvider)).future).then<void>((_) {}).catchError((_) {}),
    ]);
  }

  /// The money plan's part of the page (ADR 0036): the month bar, Left to spend (or the invitation), the month-end
  /// card, the split and the budgets by bucket. An older server (no `GET /api/plan`) keeps the budgets hero.
  List<Widget> _top(BuildContext context, WidgetRef ref) {
    final month = ref.watch(planMonthProvider);
    final plan = ref.watch(planProvider(month));
    if (!plan.hasValue) {
      if (plan.hasError && !plan.isLoading) {
        return [
          InlineError(error: plan.error, subject: 'your plan', onRetry: () => ref.invalidate(planProvider(month))),
        ];
      }
      return [const _HeroSkeleton()];
    }
    final p = plan.requireValue;
    if (p == null) return [staggered(0, const _Hero())];
    final hidden = ref.watch(balanceHiddenProvider);
    final now = ref.watch(zonedNowProvider);
    final current = month.year == now.year && month.month == now.month;
    final cats = ref.watch(categoriesProvider).value ?? const [];
    final incomeBased = p.basis == PlanBasis.set || p.basis == PlanBasis.average;
    return [
      PlanMonthBar(month: month, onShift: (n) => ref.read(planMonthProvider.notifier).shift(n)),
      staggered(
        0,
        p.hasFigure
            ? PlanLeftHero(plan: p, month: month, current: current, hidden: hidden)
            : const PlanInviteHero(),
      ),
      if (current) const MonthEndCard(),
      if (p.hasFigure && p.split != null) ...[
        const SizedBox(height: AppSpace.m),
        staggered(1, SplitCard(plan: p, split: p.split!, hidden: hidden, current: current)),
      ] else if (p.hasFigure && incomeBased) ...[
        const SizedBox(height: AppSpace.m),
        staggered(1, const SplitInviteRow()),
      ],
      staggered(2, BucketBudgets(plan: p, categories: cats, hidden: hidden)),
    ];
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
      sections.addAll([
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.l, AppSpace.xs, AppSpace.s),
          child: Semantics(
            header: true,
            child: Text(g.header, style: t.titleMedium?.copyWith(color: c.ink2)),
          ),
        ),
        if (ready.isNotEmpty) _Tiles(entries: ready, firstIndex: at),
      ]);
      at += g.entries.length;
    }
    return DetailScaffold(
      title: 'Plan',
      onRefresh: () => _refresh(ref),
      children: [
        ..._top(context, ref),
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
    final month = _thisMonth(ref.watch(zonedNowProvider));
    final budgets = ref.watch(budgetsProvider(month));
    final accounts = ref.watch(accountsProvider);
    final hidden = ref.watch(balanceHiddenProvider);

    final totals = budgets.hasValue ? BudgetTotals.of(budgets.requireValue) : null;
    if (totals != null) {
      return _LeftHero(totals: totals, month: month, hidden: hidden);
    }

    final worth = accounts.hasValue ? AccountTotals.of(accounts.requireValue) : null;
    final budgetsSettled = budgets.hasValue || (budgets.hasError && !budgets.isLoading);
    if (!budgetsSettled) return const _HeroSkeleton();
    if (worth != null) return _WorthHero(worth: worth, hidden: hidden);
    if (!accounts.hasValue && !(accounts.hasError && !accounts.isLoading)) return const _HeroSkeleton();
    // Budgets failed and there is no net worth to show instead: say so, never the "plan your month" invite.
    if (!budgets.hasValue) {
      return InlineError(
        error: budgets.error,
        subject: 'your budgets',
        onRetry: () {
          ref.invalidate(budgetsProvider);
          ref.invalidate(accountsProvider);
        },
      );
    }
    return const _InviteHero();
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
      child: _ringLabel(context, totals.percentLabel, t.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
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
          '$label, ${hidden ? 'hidden' : spokenPaise(shown)}, $detail, ${totals.percentSpoken} used. Opens budgets',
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
  Widget build(BuildContext context) =>
      const SkeletonRegion(label: 'Loading your plan', child: SkeletonHero(height: 140, ring: true));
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

  /// What a tile says when its figures failed to load (the page is still usable: the tile opens the tool, which
  /// has its own Retry).
  static const _failed = _Live(caption: "Couldn't load", spoken: "couldn't load");

  /// No session (after Sign out) is not a failure: the plain subtitle, nothing alarming.
  static _Live _failedOr(Object? error) => isNotConnected(error) ? const _Live() : _failed;

  /// Null while loading; "Couldn't load" on an error; the plain subtitle when there is nothing to show yet.
  (_Live?, bool) _live(WidgetRef ref, bool hidden) {
    final c = ref.context.colors;
    switch (entry.section) {
      case PlanSection.accounts:
        final a = ref.watch(accountsProvider);
        if (a.isLoading && !a.hasValue) return (null, true);
        if (a.hasError && !a.hasValue) return (_failedOr(a.error), false);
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
        final b = ref.watch(budgetsProvider(_thisMonth(ref.watch(zonedNowProvider))));
        if (b.isLoading && !b.hasValue) return (null, true);
        if (b.hasError && !b.hasValue) return (_failedOr(b.error), false);
        final tot = b.hasValue ? BudgetTotals.of(b.requireValue) : null;
        if (tot == null) return (const _Live(), false);
        final tone = tot.over ? c.expense : (tot.percent >= 80 ? c.amber : c.income);
        return (
          _Live(
            figure: hidden ? null : tot.left.abs(),
            figureText: hidden ? '••••' : null,
            caption: tot.over ? 'over budget' : 'left to spend',
            ring: tot.used,
            ringLabel: tot.percentLabel,
            tone: tone,
            spoken:
                '${tot.percentSpoken} used, ${hidden ? 'hidden' : '${spokenPaise(tot.left.abs())} ${tot.over ? 'over' : 'left'}'}',
          ),
          false,
        );
      case PlanSection.cards:
        final cc = ref.watch(creditSummaryProvider);
        if (cc.isLoading && !cc.hasValue) return (null, true);
        if (cc.hasError && !cc.hasValue) return (_failedOr(cc.error), false);
        final sum = cc.hasValue ? cc.requireValue : null;
        if (sum == null || sum.cards.isEmpty) return (const _Live(), false);
        final due = sum.totalOwed;
        final tone = due > 0 ? c.amber : c.income;
        return (
          _Live(
            figure: due > 0 && !hidden ? due : null,
            figureText: due > 0 ? (hidden ? '••••' : null) : null,
            caption: due > 0 ? 'owed on cards' : 'nothing owed',
            ring: sum.used,
            ringLabel: sum.usedLabel,
            tone: tone,
            spoken: due > 0 ? '${hidden ? 'amount hidden' : spokenPaise(due)} owed on cards' : 'nothing owed on cards',
          ),
          false,
        );
      case PlanSection.recurring:
        final r = ref.watch(recurringProvider);
        if (r.isLoading && !r.hasValue) return (null, true);
        if (r.hasError && !r.hasValue) return (_failedOr(r.error), false);
        if (!r.hasValue || r.requireValue.isEmpty) return (const _Live(), false);
        final today = ref.watch(todayProvider);
        final due = dueNowCount(r.requireValue, today);
        final soonest = soonestDue(r.requireValue);
        if (due == 0 && soonest == null) return (const _Live(caption: 'nothing scheduled'), false);
        return (
          _Live(
            figureText: due > 0 ? '$due' : null,
            caption: due > 0 ? 'due now' : 'next due ${shortDate(soonest!, today: today)}',
            tone: due > 0 ? c.amber : null,
            spoken: due > 0 ? '$due due now' : 'next due ${shortDate(soonest!, today: today)}',
          ),
          false,
        );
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
      figure = const SkeletonRegion(child: SkeletonBox(width: 90, height: 18, radius: 9));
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
