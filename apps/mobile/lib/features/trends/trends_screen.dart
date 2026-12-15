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
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';
import '../activity/add_transaction_flow.dart';
import 'category_table.dart';
import 'payees_list.dart';
import 'trends_chart.dart';
import 'trends_provider.dart';
import 'trends_skeleton.dart';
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

  /// How many months [_shown] was asked for: a switch of range dims the chart until the new answer lands.
  int _shownMonths = 6;

  TrendsQuery get _query => (months: _months, period: _picked);

  void _setMonths(int months) => setState(() {
    _months = months;
    _picked = null;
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
    if (async.hasValue) {
      _shown = async.requireValue;
      _shownMonths = _months;
    }
    final shown = _shown;
    // Another range asked for and not here yet: the old chart stays, dimmed and not tappable.
    final stale = shown != null && !async.hasValue && _shownMonths != _months;
    final hidden = ref.watch(balanceHiddenProvider);
    final categories = ref.watch(categoriesProvider).value;

    Widget region(Widget loading, Widget Function(Trends t) data) => AsyncView<Trends>(
      value: async,
      subject: 'your trends',
      loading: loading,
      onRetry: _retry,
      keepPrevious: true,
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
        const TrendsSkeleton(),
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
          Opacity(
            opacity: stale ? AsyncView.dimmedOpacity : 1,
            child: IgnorePointer(
              ignoring: stale,
              child: Semantics(
                hint: stale ? 'Loading' : null,
                child: _Summary(trends: shown, picked: _picked, hidden: hidden, onSelect: (i) => _select(shown, i)),
              ),
            ),
          ),
          if (shown.hasHistory) ...[
            const SizedBox(height: AppSpace.l),
            region(
              const TrendsTablesSkeleton(),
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
          key: const Key('trendsRange'),
          values: const [6, 12],
          labelOf: (m) => '$m months',
          selected: _months,
          onChanged: _setMonths,
        ),
        const SizedBox(height: AppSpace.m),
        body,
        const SizedBox(key: Key('trendsEnd'), height: AppSpace.l),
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
    return DecoratedBox(
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.row)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Heading(periods: periods, period: p, hidden: hidden),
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
            // Part of the card, so it never lands above content after the load.
            if (trends.monthStartsOn != 1) ...[
              const SizedBox(height: AppSpace.s),
              Text(monthStartNote(trends.monthStartsOn), style: t.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// The picked month's title (its dates and "so far" note) and its summary line. At large text the two wrap a line
/// differently from one month to the next, so the block is never shorter than the tallest month's: picking another
/// month moves nothing below it.
class _Heading extends StatefulWidget {
  const _Heading({required this.periods, required this.period, required this.hidden});
  final List<TrendsPeriod> periods;
  final TrendsPeriod period;
  final bool hidden;

  static String title(TrendsPeriod p) {
    final note = partialNote(p);
    return note == null ? periodRange(p) : '${periodRange(p)} ($note)';
  }

  @override
  State<_Heading> createState() => _HeadingState();
}

class _HeadingState extends State<_Heading> {
  // The tallest title and summary, measured once per (periods, hidden, width, text size, styles), not on every pick.
  Object? _key;
  double _title = 0;
  double _summary = 0;

  double _height(String text, TextStyle? style, double width, TextScaler scaler) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout(maxWidth: width);
    final h = p.height;
    p.dispose();
    return h;
  }

  void _measure(double width, TextScaler scaler, TextStyle? titleStyle, TextStyle? summaryStyle) {
    final key = (widget.periods, widget.hidden, width, scaler, titleStyle, summaryStyle);
    if (key == _key) return;
    _key = key;
    // The title and the summary are held apart: the current month has the longest title (its "so far" note), a
    // full month the longest summary (it has the savings rate), and the loading skeleton counts the same two.
    var title = 0.0;
    var summary = 0.0;
    for (final q in widget.periods) {
      final a = _height(_Heading.title(q), titleStyle, width, scaler);
      final b = _height(summaryLine(q, hidden: widget.hidden), summaryStyle, width, scaler);
      if (a > title) title = a;
      if (b > summary) summary = b;
    }
    _title = title;
    _summary = summary;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        _measure(box.maxWidth, scaler, t.titleSmall, t.bodyMedium);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: _title),
              child: Semantics(liveRegion: true, child: Text(_Heading.title(widget.period), style: t.titleSmall)),
            ),
            const SizedBox(height: AppSpace.xs),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: _summary),
              child: Text(summaryLine(widget.period, hidden: widget.hidden), style: t.bodyMedium),
            ),
          ],
        );
      },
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
