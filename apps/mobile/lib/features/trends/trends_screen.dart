import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/models.dart' show Category;
import '../../core/api/trends_api.dart';
import '../../core/categories.dart';
import '../../core/providers.dart';
import '../../shared/async_view.dart';
import '../../shared/premium.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';
import '../activity/add_transaction_flow.dart';
import 'category_table.dart';
import 'payees_list.dart';
import 'trends_chart.dart';
import 'trends_provider.dart';
import 'trends_text.dart';

/// Trends (`/plan/trends`, pushed over the Plan tab): the history of the months. A stacked bar per month, the
/// selected month's words, its categories against the usual and its top payees. Tap or drag along the chart to pick
/// another month; the table and payees follow. Hide balance masks every figure, spoken ones too.
class TrendsScreen extends ConsumerStatefulWidget {
  const TrendsScreen({super.key});

  @override
  ConsumerState<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends ConsumerState<TrendsScreen> {
  int _months = 6;

  /// The period the person picked (YYYY-MM), null for the current one.
  String? _picked;

  /// The last answer, so a pick of another month keeps the chart on screen while the table loads.
  Trends? _shown;

  TrendsQuery get _query => (months: _months, period: _picked);

  void _setMonths(int months) => setState(() {
    _months = months;
    _picked = null;
    _shown = null;
  });

  void _select(Trends t, int index) {
    final p = t.periods[index];
    setState(() => _picked = p.current ? null : p.key);
  }

  Future<void> _refresh() async {
    ref.invalidate(trendsProvider);
    await ref.read(trendsProvider(_query).future).then<void>((_) {}).catchError((_) {});
  }

  void _retry() => ref.invalidate(trendsProvider(_query));

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(trendsProvider(_query));
    if (async.hasValue) _shown = async.requireValue;
    final shown = _shown;
    final hidden = ref.watch(balanceHiddenProvider);
    final categories = ref.watch(categoriesProvider).value;

    Widget region(Widget loading, Widget Function(Trends t) data) => AsyncView<Trends>(
      value: async,
      subject: 'your trends',
      loading: loading,
      onRetry: _retry,
      error: (error) => isOldServer(error)
          ? const EmptyState(
              icon: Icons.system_update_alt_rounded,
              title: 'Update the server',
              message: 'This server is too old to show trends here.',
            )
          : ErrorState(error: error, subject: 'your trends', onRetry: _retry),
      data: data,
    );

    final Widget body;
    if (shown == null) {
      body = region(
        const _TrendsSkeleton(),
        (t) => _Content(
          trends: t,
          picked: _picked,
          hidden: hidden,
          categories: categories,
          onSelect: (i) => _select(t, i),
        ),
      );
    } else {
      // A pick of another month: the chart stays, the table and payees wait for their answer.
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Summary(trends: shown, picked: _picked, hidden: hidden, onSelect: (i) => _select(shown, i)),
          if (shown.hasHistory) ...[
            const SizedBox(height: AppSpace.l),
            region(
              const _RowsSkeleton(),
              (t) => _Tables(trends: t, hidden: hidden, categories: categories),
            ),
          ],
        ],
      );
    }

    return DetailScaffold(
      title: 'Trends',
      onRefresh: _refresh,
      children: [
        SegmentedPills<int>(
          values: const [6, 12],
          labelOf: (m) => '$m months',
          selected: _months,
          onChanged: _setMonths,
        ),
        if (shown != null && shown.monthStartsOn != 1)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s, left: AppSpace.xs),
            child: Text(monthStartNote(shown.monthStartsOn), style: Theme.of(context).textTheme.bodySmall),
          ),
        const SizedBox(height: AppSpace.m),
        body,
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

/// Chart card plus the tables, for one answer (the first load, or a refresh of the same month).
class _Content extends StatelessWidget {
  const _Content({
    required this.trends,
    required this.picked,
    required this.hidden,
    required this.categories,
    required this.onSelect,
  });
  final Trends trends;
  final String? picked;
  final bool hidden;
  final List<Category>? categories;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Summary(trends: trends, picked: picked, hidden: hidden, onSelect: onSelect),
      if (trends.hasHistory) ...[
        const SizedBox(height: AppSpace.l),
        _Tables(trends: trends, hidden: hidden, categories: categories),
      ],
    ],
  );
}

class _Tables extends StatelessWidget {
  const _Tables({required this.trends, required this.hidden, required this.categories});
  final Trends trends;
  final bool hidden;
  final List<Category>? categories;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CategoryTable(trends: trends, categories: categories, hidden: hidden),
      const SizedBox(height: AppSpace.l),
      PayeesList(payees: trends.payees, hidden: hidden),
    ],
  );
}

/// The chart card with the selected month's words, or the empty state while there is no money to draw.
class _Summary extends StatelessWidget {
  const _Summary({required this.trends, required this.picked, required this.hidden, required this.onSelect});
  final Trends trends;
  final String? picked;
  final bool hidden;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final periods = trends.periods;
    if (periods.isEmpty || !trends.hasHistory) return const _Empty();
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    var index = periods.indexWhere((p) => p.key == (picked ?? trends.selectedPeriod?.key));
    if (index < 0) index = periods.length - 1;
    final p = periods[index];
    final note = partialNote(p);
    return DecoratedBox(
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.row)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(note == null ? periodRange(p) : '${periodRange(p)} ($note)', style: t.titleSmall),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(summaryLine(p, hidden: hidden), style: t.bodyMedium),
            const SizedBox(height: AppSpace.m),
            TrendsChart(
              periods: periods,
              split: trends.split,
              selected: index,
              hidden: hidden,
              onSelect: onSelect,
            ),
            const SizedBox(height: AppSpace.m),
            TrendsLegend(split: trends.split),
            if (periods.length == 1) ...[
              const SizedBox(height: AppSpace.s),
              Text("Next month you'll see how it compares.", style: t.bodySmall),
            ] else if (periods.last.current) ...[
              const SizedBox(height: AppSpace.s),
              Text('This month is not over yet, so its bar is still growing.', style: t.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: LucideIcons.chartColumnBig,
    title: 'Trends fill in after your first month.',
    message: 'Add what you spend and what comes in, and the months line up here.',
    action: FilledButton(onPressed: () => addTransactionFlow(context), child: const Text('New entry')),
  );
}

/// Chart-shaped placeholder plus rows, the size of what lands.
class _TrendsSkeleton extends StatelessWidget {
  const _TrendsSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonRegion(
    label: 'Loading trends',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SkeletonBox(height: trendsChartHeight + 96, radius: AppRadii.row),
        const SizedBox(height: AppSpace.l),
        for (var i = 0; i < 5; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.rowGap),
          const SkeletonBox(height: 56, radius: AppRadii.row),
        ],
      ],
    ),
  );
}

class _RowsSkeleton extends StatelessWidget {
  const _RowsSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonRegion(
    label: 'Loading this month',
    child: Column(
      children: [
        for (var i = 0; i < 5; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.rowGap),
          const SkeletonBox(height: 56, radius: AppRadii.row),
        ],
      ],
    ),
  );
}
