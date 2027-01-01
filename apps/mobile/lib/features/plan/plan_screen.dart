import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/budgets.dart';
import '../../core/plan.dart';
import '../../core/api/plan_api.dart' show MoneyPlan, PlanBasis;
import '../../core/api/recurring_api.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/providers.dart';
import '../../core/recurring.dart';
import '../../shared/premium.dart';
import '../../shared/window_class.dart';
import '../../shared/error_text.dart';
import '../../shared/large_title_scaffold.dart';
import '../../shared/async_view.dart' show AsyncView;
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/states.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../shared/sized_skeleton.dart';
import 'month_end_card.dart';
import 'plan_figures.dart';
import 'plan_hero.dart';
import 'plan_sample.dart';
import 'split_card.dart';
import '../../core/dates.dart';
import '../../core/realtime/realtime_dispatcher.dart';

/// The tools behind the Plan page. [PlanEntry.section] picks the live figure a
/// ready tile shows.
enum PlanSection { budgets, recurring, weekly, trends }

/// One tool on the Plan page. A tool is listed only once its screen exists: add its route here and in
/// `lib/router.dart`.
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
  PlanGroup('Tools', [
    PlanEntry(
      section: PlanSection.budgets,
      title: 'Budgets',
      subtitle: 'Monthly limits per category',
      icon: LucideIcons.wallet,
      color: RowColors.green,
      route: '/plan/budgets',
    ),
    PlanEntry(
      section: PlanSection.recurring,
      title: 'Bills',
      subtitle: 'Rent, subscriptions and salary that repeat',
      icon: LucideIcons.calendarClock,
      color: RowColors.amber,
      route: '/plan/recurring',
    ),
    PlanEntry(
      section: PlanSection.weekly,
      title: 'Weekly recap',
      subtitle: 'How your week went',
      icon: LucideIcons.chartColumnBig,
      color: RowColors.indigo,
      route: '/weekly-review',
    ),
    PlanEntry(
      section: PlanSection.trends,
      title: 'Trends',
      subtitle: 'Spending month by month',
      icon: LucideIcons.chartLine,
      color: RowColors.teal,
      route: '/plan/trends',
    ),
  ]),
];

/// The budgets month Plan summarises: always this month, whatever month the
/// Budgets screen was left on (same key, so both share one fetch).
DateTime _thisMonth(DateTime now) => DateTime(now.year, now.month);

/// Plan (a tab): the home of the month. Leads with what
/// is left to spend this month, then one tile per tool with a live figure.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

/// Keys of what sits below the plan's top part and above the tools, the same on the skeleton and the loaded page
/// (`test/no_shift_money_test.dart`).
const planSplitGapKey = Key('planSplitGap');
const planToolsHeaderKey = Key('planToolsHeader');
const planEndKey = Key('planEnd');

class _PlanScreenState extends ConsumerState<PlanScreen> {
  /// The last plan that loaded and its month: while the next month loads it stays on screen, dimmed, so the page
  /// keeps its height and the month bar never goes away.
  MoneyPlan? _lastPlan;
  DateTime? _lastMonth;

  Future<void> _refresh() async {
    // One refresh of everything the page shows (plan, budgets, accounts, bills, Home), through the dispatcher.
    unawaited(ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.plan, Resource.budgets, Resource.accounts, Resource.recurring]));
    await Future.wait([
      ref.read(budgetsProvider(_thisMonth(ref.read(zonedNowProvider))).future).then<void>((_) {}).catchError((_) {}),
      ref.read(accountsProvider.future).then<void>((_) {}).catchError((_) {}),
      ref.read(planProvider(ref.read(planMonthProvider)).future).then<void>((_) {}).catchError((_) {}),
    ]);
  }

  /// The money plan's part of the page (ADR 0036): the month bar, Left to spend (or the invitation), the month-end
  /// card, and the split; the Budgets tile below summarises the budgets and opens them. An older server (no `GET /api/plan`) keeps the budgets hero.
  List<Widget> _top(BuildContext context) {
    final month = ref.watch(planMonthProvider);
    final plan = ref.watch(planProvider(month));
    final now = ref.watch(zonedNowProvider);
    // The month bar is outside every state: a month change never takes it away.
    final bar = PlanMonthBar(month: month, onShift: (n) => ref.read(planMonthProvider.notifier).shift(n));
    if (plan.hasValue) {
      _lastPlan = plan.requireValue;
      _lastMonth = month;
    } else if (plan.hasError && !plan.isLoading) {
      _lastPlan = null;
      _lastMonth = null;
      return [
        bar,
        InlineError(error: plan.error, subject: 'your plan', onRetry: () => ref.invalidate(planProvider(month))),
      ];
    }
    final DateTime shown;
    final MoneyPlan? p;
    final bool dim;
    if (plan.hasValue) {
      shown = month;
      p = plan.requireValue;
      dim = false;
    } else if (_lastMonth != null && _lastPlan != null) {
      shown = _lastMonth!;
      p = _lastPlan;
      dim = true;
    } else {
      final current = month.year == now.year && month.month == now.month;
      return [bar, _TopSkeleton(current: current)];
    }
    if (p == null) return [staggered(0, const _Hero())];
    final hidden = ref.watch(balanceHiddenProvider);
    final current = shown.year == now.year && shown.month == now.month;
    final incomeBased = p.basis == PlanBasis.set || p.basis == PlanBasis.average;
    // A past month with no figure and no money at all is before the person started: nothing to set up for it.
    final nothing = !current && !p.hasFigure && p.cameIn == 0 && p.spent == 0 && p.spentSavings == 0 && p.saved == 0;
    // Dimmed and not touchable while the new month loads; the same wrapper when it is not, so nothing remounts.
    Widget fade(Widget child) => Semantics(
      container: dim,
      hint: dim ? 'Loading' : null,
      liveRegion: dim,
      child: IgnorePointer(
        ignoring: dim,
        child: Opacity(opacity: dim ? AsyncView.dimmedOpacity : 1, child: child),
      ),
    );
    return [
      bar,
      fade(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            staggered(
              0,
              p.hasFigure
                  ? PlanLeftHero(plan: p, month: shown, current: current, hidden: hidden)
                  : nothing
                  ? EmptyState(
                      icon: LucideIcons.calendar,
                      title: 'Nothing recorded in ${DateFormat('MMMM y').format(shown)}',
                      message: 'Trace counts from your first payment.',
                    )
                  : const PlanInviteHero(),
            ),
            if (current) const MonthEndCard(),
            if (p.hasFigure && p.split != null) ...[
              const SizedBox(key: planSplitGapKey, height: AppSpace.m),
              staggered(1, SplitCard(plan: p, split: p.split!, hidden: hidden, current: current)),
            ] else if (p.hasFigure && incomeBased) ...[
              const SizedBox(key: planSplitGapKey, height: AppSpace.m),
              staggered(1, const SplitInviteRow()),
            ],
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Each group arrives a beat after the one above (Entrance caps the delay).
    final sections = <Widget>[];
    var at = 1;
    for (final g in planGroups) {
      final ready = g.entries.where((e) => e.ready).toList();
      sections.addAll([
        SectionHeader(g.header, key: planToolsHeaderKey),
        if (ready.isNotEmpty) _Tiles(entries: ready, firstIndex: at),
      ]);
      at += g.entries.length;
    }
    return LargeTitleScaffold(
      title: 'Plan',
      showProfile: true,
      onRefresh: _refresh,
      children: [
        ..._top(context),
        ...sections,
        // Zero height: `tabBarClearance` already leaves the dock gap (re-audit R23); the key stays for the shift test.
        const SizedBox(key: planEndKey),
      ],
    );
  }
}

/// Past this text scale a two-up row no longer fits a word like "Accounts",
/// so tiles go one to a row and the hero ring moves above its text.
bool _bigText(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// The Budgets tile's ring. 56, so "100%" at 12 sp (the floor) fits inside at the clamped 120% without the label
/// scaling down (audit H21).
const double _tileRing = 56;

/// Text inside a ring: the ring is a fixed size, so its label stops growing
/// at 120% (the figure beside it keeps the user's size).
Widget _ringLabel(BuildContext context, String text, TextStyle? style) => MediaQuery.withClampedTextScaling(
  maxScaleFactor: 1.2,
  child: FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, style: style),
  ),
);

String _money(int paise, bool hidden) => hidden ? '••••' : formatWhole(paise);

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
        onRetry: () => unawaited(
          ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.budgets, Resource.accounts]),
        ),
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
      child: _ringLabel(context, totals.percentLabel, t.labelLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodyMedium),
        const SizedBox(height: AppSpace.xs),
        HeroFigure(
          text: hidden ? '••••' : formatLimit(shown),
          paise: hidden ? null : shown,
          format: countingWhole(shown),
          style: moneyFor(context, MoneySize.display, color: over ? c.expense : c.ink),
        ),
        const SizedBox(height: AppSpace.s),
        Text(detail, style: t.bodySmall),
      ],
    );
    return Slab(
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.gutter),
      onTap: () => context.push('/plan/budgets'),
      semanticLabel:
          '$label, ${hidden ? 'hidden' : spokenShown(shown)}, $detail, ${totals.percentSpoken} used. Opens budgets',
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
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.gutter),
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
            style: moneyFor(context, MoneySize.display, color: worth.total < 0 ? c.expense : c.ink),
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
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.gutter),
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

/// The plan's top part while the first month loads: the real hero and split card laid out from a typical plan
/// (`sampleMoneyPlan`) with bars drawn over them, and the month-end card's own slot (the real `MonthEndCard`, which
/// reserves its room while last month loads), so the tools land where they were.
class _TopSkeleton extends ConsumerWidget {
  const _TopSkeleton({required this.current});
  final bool current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final month = ref.watch(planMonthProvider);
    final sample = sampleMoneyPlan(month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The real hero and split card, from a typical plan, set the heights (so a sentence that wraps at large text
        // wraps here too); bars are drawn over them.
        SkeletonRegion(
          label: 'Loading your plan',
          child: SizedSkeleton(
            sample: PlanLeftHero(plan: sample, month: month, current: current, hidden: false),
            skeleton: const SkeletonHero(height: 0),
          ),
        ),
        if (current) const MonthEndCard(),
        const SizedBox(key: planSplitGapKey, height: AppSpace.m),
        SkeletonRegion(
          label: 'Loading your split',
          child: SizedSkeleton(
            sample: SplitCard(plan: sample, split: sample.split!, hidden: false, current: current),
            skeleton: Slab(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SkeletonText(style: t.titleSmall, widths: const [0.5]),
                  const SizedBox(height: AppSpace.m),
                  const SkeletonBox(height: 8, radius: 4),
                  const SizedBox(height: AppSpace.m),
                  const SkeletonBox(height: 8, radius: 4),
                  const SizedBox(height: AppSpace.m),
                  const SkeletonBox(height: 8, radius: 4),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One bar the height of a line of [style], at a fraction of 160: like `SkeletonText` but with no `LayoutBuilder`, so it
/// can sit in the tiles' `IntrinsicHeight` row.
Widget _bar(BuildContext context, TextStyle? style, double fraction) {
  final line = skeletonLineHeight(context, style);
  return SizedBox(
    height: line,
    child: Align(
      alignment: Alignment.centerLeft,
      child: SkeletonBox(width: 160 * fraction, height: line * 0.58, radius: line * 0.29),
    ),
  );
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
            ? staggered(firstIndex + i, _Tile(entry: pair[0], wide: !_bigText(context)))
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
                '${tot.percentSpoken} used, ${hidden ? 'hidden' : '${spokenShown(tot.left.abs())} ${tot.over ? 'over' : 'left'}'}',
          ),
          false,
        );
      case PlanSection.weekly:
      case PlanSection.trends:
        return (const _Live(), false);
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
    // While the budgets figures load the ring, the figure and the caption are bars at their real sizes, so the tile
    // does not grow when they land.
    final ring = loading && entry.section == PlanSection.budgets
        ? const SkeletonBox(height: _tileRing, circle: true)
        : l.ring == null
        ? null
        : ProgressRing(
            value: l.ring!,
            color: l.tone ?? entry.color,
            size: _tileRing,
            stroke: 5,
            child: _ringLabel(
              context,
              l.ringLabel ?? '',
              t.labelSmall?.copyWith(fontWeight: FontWeight.w600, color: c.ink),
            ),
          );

    // Only the Budgets tile always has a figure, a caption and a ring to come; the Bills tile may have none (then it
    // says its plain subtitle), so while it loads it shows that subtitle instead of bars.
    final bars = loading && entry.section == PlanSection.budgets;
    Widget figure;
    if (bars) {
      figure = SkeletonRegion(child: _bar(context, moneyFor(context, MoneySize.large), 0.6));
    } else if (l.figure != null || l.figureText != null) {
      figure = HeroFigure(
        text: l.figureText ?? '',
        paise: l.figure,
        format: countingWhole(l.figure ?? 0),
        style: moneyFor(context, MoneySize.large),
      );
    } else {
      figure = const SizedBox.shrink();
    }
    final captionText = bars
        ? null
        : (l.caption ?? (l.figure == null && l.figureText == null ? entry.subtitle : null));
    final semantic = loading ? '${entry.title}, loading' : '${entry.title}, ${l.spoken ?? entry.subtitle}';

    // Icon and ring share one top, so the icons in a row of tiles line up (re-audit R29).
    final head = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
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
        if (bars) ...[
          const SizedBox(height: 2),
          SkeletonRegion(child: _bar(context, t.bodySmall, 0.7)),
        ] else if (captionText != null) ...[
          if (l.figure != null || l.figureText != null) const SizedBox(height: 2),
          Text(captionText, style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ],
    );

    return Slab(
      padding: const EdgeInsets.all(AppSpace.gutter),
      onTap: () => context.push(entry.route!),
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
